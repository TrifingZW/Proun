import { common } from '@kit.AbilityKit';
import { AgentRunner } from '../domain/agent/AgentRunner';
import { Session, SessionKind } from '../domain/models/Session';
import { TaskRule } from '../domain/tasks/Task';
import { TaskGateway } from '../domain/tasks/TaskGateway';
import { WatchSpec } from '../domain/watch/WatchModels';
import { TaskScheduler } from '../domain/tasks/TaskPorts';
import { CallPhoneTool } from '../domain/tools/CallPhoneTool';
import { ToolRegistry, ToolRunContext } from '../domain/tools/AgentTool';
import { DelegateTaskTool } from '../domain/tools/DelegateTaskTool';
import { SendSmsTool } from '../domain/tools/SendSmsTool';
import { SetAlarmTool } from '../domain/tools/SetAlarmTool';
import { WatchTopicTool } from '../domain/tools/WatchTopicTool';
import { DefaultToolRunContext } from '../infra/platform/HarmonyGateways';
import { OpenAiClient } from '../infra/llm/OpenAiClient';
import { LlmClient } from '../infra/llm/LlmClient';
import { AppPreferences } from '../infra/storage/AppPreferences';
import { Database } from '../infra/storage/Database';
import { ModelConfigRepository } from '../infra/storage/ModelConfigRepository';
import { SecretStore } from '../infra/storage/SecretStore';
import { SessionRepository } from '../infra/storage/SessionRepository';
import { TaskRepository } from '../infra/storage/TaskRepository';
import { WatchRepository } from '../infra/storage/WatchRepository';
import { HarmonyTaskScheduler } from '../infra/tasks/HarmonyTaskScheduler';
import { HarmonyHttpFetcher } from '../infra/web/HttpFetcher';
import { HarmonyFeedGateway } from '../infra/web/HarmonyFeedGateway';
import { HarmonySearchGateway } from '../infra/web/HarmonySearchGateway';
import { SearchConfigStore } from '../infra/web/SearchConfigStore';
import { SearchGateway } from '../domain/watch/WatchPorts';
import { TaskExecutionRouter } from './TaskExecutionRouter';
import { TaskExecutor } from './TaskExecutor';
import { TaskModelResolver } from './TaskModelResolver';
import { TaskService } from './TaskService';
import { WatchExecutor } from './WatchExecutor';

const MAX_AGENT_STEPS: number = 8;

/**
 * 任务执行模式占位网关：任务运行的可用工具中已移除 delegate_task/watch_topic，不会调用创建任务。
 */
class UnsupportedTaskGateway implements TaskGateway {
  async createTask(goal: string, rule: TaskRule): Promise<string> {
    throw new Error('后台委托任务不能创建新的委托任务');
  }

  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    throw new Error('后台任务不能创建新的关注任务');
  }
}

/**
 * 应用依赖容器，集中构造并对外提供仓储、模型客户端、工具注册表、任务服务与智能体运行器。
 */
export class AppServices {
  readonly database: Database;
  readonly prefs: AppPreferences;
  readonly secrets: SecretStore;
  readonly sessions: SessionRepository;
  readonly modelConfigs: ModelConfigRepository;
  readonly tasks: TaskRepository;
  readonly watch: WatchRepository;
  readonly llm: LlmClient;
  readonly tools: ToolRegistry;
  readonly taskTools: ToolRegistry;
  readonly runner: AgentRunner;
  readonly toolContext: ToolRunContext;
  readonly taskScheduler: TaskScheduler;
  readonly taskExecutor: TaskExecutor;
  readonly taskService: TaskService;
  readonly searchConfig: SearchConfigStore;
  readonly searchGateway: SearchGateway;

  private constructor(context: common.Context, database: Database, prefs: AppPreferences) {
    this.database = database;
    this.prefs = prefs;
    this.secrets = new SecretStore();
    this.sessions = new SessionRepository(database);
    this.modelConfigs = new ModelConfigRepository(database);
    this.tasks = new TaskRepository(database);
    this.watch = new WatchRepository(database);
    this.llm = new OpenAiClient();

    this.tools = new ToolRegistry();
    this.taskTools = new ToolRegistry();
    const alarmTool = new SetAlarmTool();
    const phoneTool = new CallPhoneTool();
    const smsTool = new SendSmsTool();
    this.tools.register(alarmTool);
    this.tools.register(phoneTool);
    this.tools.register(smsTool);
    this.tools.register(new DelegateTaskTool());
    this.tools.register(new WatchTopicTool());
    this.taskTools.register(alarmTool);
    this.taskTools.register(phoneTool);
    this.taskTools.register(smsTool);

    this.taskScheduler = new HarmonyTaskScheduler(context);
    const taskToolContext: ToolRunContext = new DefaultToolRunContext(context, new UnsupportedTaskGateway());
    this.taskExecutor = new TaskExecutor(this.llm, this.taskTools, taskToolContext, this.sessions,
      this.modelConfigs, this.secrets, this.prefs);

    // 1) 关注任务依赖：受控 HTTP、Feed/搜索网关、模型解析与执行器
    const httpFetcher = new HarmonyHttpFetcher();
    const feedGateway = new HarmonyFeedGateway(httpFetcher);
    this.searchConfig = new SearchConfigStore(this.prefs, this.secrets);
    this.searchGateway = new HarmonySearchGateway(httpFetcher, this.searchConfig);
    const modelResolver = new TaskModelResolver(this.modelConfigs, this.secrets, this.prefs);
    const watchExecutor = new WatchExecutor(this.llm, modelResolver, feedGateway, this.searchGateway, this.watch);
    const executionRouter = new TaskExecutionRouter(this.taskExecutor, watchExecutor);

    const sessionRepository = this.sessions;
    const createTaskSession = async (title: string): Promise<string> => {
      const session = new Session(title, SessionKind.TASK);
      await sessionRepository.insertSession(session);
      return session.id;
    };
    const deleteTaskSession = async (sessionId: string): Promise<void> => {
      await sessionRepository.deleteSession(sessionId);
    };
    const searchGateway = this.searchGateway;
    const searchConfigured = async (): Promise<boolean> => {
      return await searchGateway.isConfigured();
    };
    this.taskService = new TaskService(this.tasks, this.taskScheduler, executionRouter,
      createTaskSession, deleteTaskSession, () => Date.now(), searchConfigured);

    this.toolContext = new DefaultToolRunContext(context, this.taskService);
    this.runner = new AgentRunner(this.llm, this.tools, MAX_AGENT_STEPS);
  }

  /**
   * 初始化数据库与偏好存储并构造依赖容器。
   * @param context 应用或扩展上下文。
   * @returns 依赖容器实例。
   */
  static async create(context: common.Context): Promise<AppServices> {
    const database = await Database.open(context);
    const prefs = await AppPreferences.open(context);
    const services = new AppServices(context, database, prefs);
    return services;
  }
}
