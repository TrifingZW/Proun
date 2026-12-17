import { CancelToken } from '../common/CancelToken';
import { AgentEventListener, AgentEvent, AgentEventType } from '../domain/models/AgentEvent';
import { ChatMessage, MessageRole, ToolCall } from '../domain/models/ChatMessage';
import { ModelConfig } from '../domain/models/ModelConfig';
import { buildSystemPrompt } from '../domain/agent/PromptBuilder';
import { AgentRunRequest, AgentRunner, ToolConfirmationHandler } from '../domain/agent/AgentRunner';
import { Task } from '../domain/tasks/Task';
import { describeTaskSchedule } from '../domain/tasks/TaskSchedule';
import { TaskRunExecutor, TaskRunOutcome, TaskRunOutcomeKind } from '../domain/tasks/TaskPorts';
import { ToolRegistry, ToolRunContext } from '../domain/tools/AgentTool';
import { ToolDefinition } from '../domain/models/ToolDefinition';
import { formatDateTime } from '../common/TimeFormat';
import { KEY_ACTIVE_CONFIG } from '../common/AppConstants';
import { LlmClient } from '../infra/llm/LlmClient';
import { AppPreferences } from '../infra/storage/AppPreferences';
import { ModelConfigRepository } from '../infra/storage/ModelConfigRepository';
import { SecretStore } from '../infra/storage/SecretStore';
import { SessionRepository } from '../infra/storage/SessionRepository';

const TASK_MAX_STEPS: number = 6;

/**
 * 自动暂停模式下不会被调用，仅满足运行请求接口。
 */
class DenyConfirmationHandler implements ToolConfirmationHandler {
  async confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    return false;
  }
}

/**
 * 收集任务运行产生的事件与需要持久化的消息。
 */
class TaskRunListener implements AgentEventListener {
  messages: ChatMessage[] = [];
  finalAnswer: string = '';
  error: string = '';
  paused: boolean = false;
  cancelled: boolean = false;

  onEvent(event: AgentEvent): void {
    if (event.type === AgentEventType.ASSISTANT_COMPLETED ||
      event.type === AgentEventType.ASSISTANT_INTERRUPTED ||
      event.type === AgentEventType.TOOL_COMPLETED) {
      if (event.message !== null) {
        this.messages.push(event.message);
      }
      return;
    }
    if (event.type === AgentEventType.RUN_COMPLETED) {
      this.finalAnswer = event.finalAnswer;
      return;
    }
    if (event.type === AgentEventType.RUN_PAUSED) {
      this.paused = true;
      return;
    }
    if (event.type === AgentEventType.RUN_CANCELLED) {
      this.cancelled = true;
      return;
    }
    if (event.type === AgentEventType.RUN_FAILED) {
      this.error = event.error;
    }
  }
}

/**
 * 执行单个已抢占任务的执行器：加载历史、复用 AgentRunner 并持久化任务会话消息。
 */
export class TaskExecutor implements TaskRunExecutor {
  private llm: LlmClient;
  private taskTools: ToolRegistry;
  private toolContext: ToolRunContext;
  private sessions: SessionRepository;
  private modelConfigs: ModelConfigRepository;
  private secrets: SecretStore;
  private prefs: AppPreferences;

  constructor(llm: LlmClient, taskTools: ToolRegistry, toolContext: ToolRunContext,
    sessions: SessionRepository, modelConfigs: ModelConfigRepository, secrets: SecretStore,
    prefs: AppPreferences) {
    this.llm = llm;
    this.taskTools = taskTools;
    this.toolContext = toolContext;
    this.sessions = sessions;
    this.modelConfigs = modelConfigs;
    this.secrets = secrets;
    this.prefs = prefs;
  }

  /**
   * 解析当前生效的模型配置。
   * @returns 模型配置。
   */
  private async resolveActiveConfig(): Promise<ModelConfig> {
    const configs = await this.modelConfigs.listConfigs();
    if (configs.length === 0) {
      throw new Error('尚未配置模型，无法执行委托任务');
    }
    const activeId = await this.prefs.getString(KEY_ACTIVE_CONFIG, '');
    for (let i = 0; i < configs.length; i++) {
      if (configs[i].id === activeId) {
        return configs[i];
      }
    }
    return configs[0];
  }

  /**
   * 构造任务执行提示词。
   * @param tools 任务可用工具定义。
   * @param now 当前时间。
   * @param task 任务。
   * @returns 系统提示词。
   */
  private buildTaskSystemPrompt(tools: ToolDefinition[], now: Date, task: Task): string {
    const base = buildSystemPrompt(tools, now);
    return `${base}\n\n当前正在执行一个到期的【委托任务】。\n` +
      `委托目标：${task.goal}\n` +
      `触发规则：${describeTaskSchedule(task.rule, task.dueAt)}\n` +
      '请直接推进该目标，不要等待用户的新消息。若调用需要用户确认的工具，系统会暂停并在用户确认后继续。';
  }

  async execute(task: Task, resume: boolean, pauseOnConfirmation: boolean,
    confirmHandler: ToolConfirmationHandler | null, cancelToken: CancelToken): Promise<TaskRunOutcome> {
    const now = Date.now();
    const config = await this.resolveActiveConfig();
    const apiKey = await this.secrets.getKey(config.id);
    const history = await this.sessions.listMessages(task.sessionId);

    if (!resume) {
      // 1) 自动执行时记录一条触发消息作为本轮任务输入
      const triggerContent = `[委托任务自动执行]\n任务目标：${task.goal}\n` +
        `触发规则：${describeTaskSchedule(task.rule, task.dueAt)}\n` +
        `本次触发时间：${formatDateTime(now)}\n请直接推进目标；如需确认的工具，系统会暂停等待用户确认。`;
      const trigger = new ChatMessage(MessageRole.USER, triggerContent);
      trigger.sessionId = task.sessionId;
      await this.sessions.appendMessage(trigger);
      history.push(trigger);
    }

    const tools = this.taskTools.definitions();
    const systemPrompt = this.buildTaskSystemPrompt(tools, new Date(now), task);
    const listener = new TaskRunListener();
    const handler: ToolConfirmationHandler = confirmHandler !== null ?
      confirmHandler : new DenyConfirmationHandler();
    const request = new AgentRunRequest(
      task.sessionId,
      config.clone(),
      apiKey,
      history,
      tools,
      systemPrompt,
      this.toolContext,
      handler,
      listener,
      cancelToken,
      pauseOnConfirmation
    );

    // 2) 复用智能体循环；任务执行禁用流式界面语义，仅收集最终消息
    const runner = new AgentRunner(this.llm, this.taskTools, TASK_MAX_STEPS);
    try {
      await runner.run(request);
    } catch (err) {
      return new TaskRunOutcome(TaskRunOutcomeKind.FAILED, '', this.describeError(err as Object));
    }

    // 3) 先持久化本轮产生的消息，再根据事件结果返回状态
    for (let i = 0; i < listener.messages.length; i++) {
      await this.sessions.appendMessage(listener.messages[i]);
    }

    if (listener.paused) {
      return new TaskRunOutcome(TaskRunOutcomeKind.PAUSED);
    }
    if (listener.cancelled) {
      return new TaskRunOutcome(TaskRunOutcomeKind.CANCELLED, '', '执行已取消');
    }
    if (listener.error.length > 0) {
      return new TaskRunOutcome(TaskRunOutcomeKind.FAILED, '', listener.error);
    }
    let answer = listener.finalAnswer.trim();
    if (answer.length === 0) {
      answer = '任务已完成。';
    }
    return new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, answer, '');
  }

  /**
   * 提取异常信息。
   * @param err 异常对象。
   * @returns 错误文本。
   */
  private describeError(err: Object): string {
    if (err instanceof Error) {
      return err.message.length > 0 ? err.message : err.name;
    }
    return '任务执行失败';
  }
}
