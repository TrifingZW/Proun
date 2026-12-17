import { common } from '@kit.AbilityKit';
import { CancelToken, errorMessage } from '../common/CancelToken';
import { KEY_ACTIVE_CONFIG, KEY_ACTIVE_SESSION } from '../common/AppConstants';
import { AgentEvent, AgentEventType, AgentEventListener } from '../domain/models/AgentEvent';
import { ChatMessage, MessageRole, ToolCall } from '../domain/models/ChatMessage';
import { ModelConfig } from '../domain/models/ModelConfig';
import { DEFAULT_SESSION_TITLE, Session } from '../domain/models/Session';
import { buildSystemPrompt } from '../domain/agent/PromptBuilder';
import { AgentRunRequest, ToolConfirmationHandler } from '../domain/agent/AgentRunner';
import { toolDisplayName } from '../domain/tools/AgentTool';
import { AppServices } from './AppServices';

const SESSION_TITLE_MAX_LENGTH: number = 20;

/**
 * 应用状态控制器，协调会话、模型配置、智能体运行与持久化。
 */
@ObservedV2
export class AgentController {
  @Trace sessions: Session[] = [];
  @Trace messages: ChatMessage[] = [];
  @Trace configs: ModelConfig[] = [];
  @Trace activeSessionId: string = '';
  @Trace activeConfigId: string = '';
  @Trace running: boolean = false;
  @Trace streamingText: string = '';
  @Trace runningStatus: string = '';
  @Trace pendingConfirmation: ToolCall | null = null;
  @Trace messageVersion: number = 0;
  @Trace errorText: string = '';
  @Trace ready: boolean = false;
  @Trace initializing: boolean = true;
  @Trace initError: string = '';

  private services: AppServices | null = null;
  private cancelToken: CancelToken | null = null;

  /**
   * 获取已初始化的应用依赖容器。
   * @returns 依赖容器或 null。
   */
  getServices(): AppServices | null {
    return this.services;
  }

  /**
   * 读取已保存的关注搜索服务提供者。
   * @returns 提供者标识，未配置返回空字符串。
   */
  async getSearchProvider(): Promise<string> {
    const services = this.requireServices();
    return services.searchConfig.getProvider();
  }

  /**
   * 保存搜索服务提供者与 API Key（密钥留空表示保留已有密钥）。
   * @param provider 提供者标识。
   * @param apiKeyInput API Key 输入。
   */
  async saveSearchConfig(provider: string, apiKeyInput: string): Promise<void> {
    const services = this.requireServices();
    await services.searchConfig.setProvider(provider.trim());
    const key = apiKeyInput.trim();
    if (key.length > 0) {
      await services.searchConfig.saveApiKey(key);
    }
  }

  /**
   * 测试搜索服务连通性。
   * @param provider 提供者标识。
   * @param apiKeyInput API Key 输入，留空时使用已保存密钥。
   * @returns 测试结果描述。
   */
  async testSearchConfig(provider: string, apiKeyInput: string): Promise<string> {
    const services = this.requireServices();
    return services.searchGateway.testConnection(provider, apiKeyInput);
  }
  private confirmResolver: ((allowed: boolean) => void) | null = null;
  private persistChain: Promise<void> = Promise.resolve();
  private sessionMutationInFlight: boolean = false;

  /**
   * 初始化依赖、模型配置、会话列表与上次活跃会话。
   * @param context UIAbility 上下文。
   */
  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.ready) {
      return;
    }
    this.initializing = true;
    this.initError = '';
    try {
      const services = await AppServices.create(context);
      this.services = services;
      this.configs = await services.modelConfigs.listConfigs();
      let activeConfig = await services.prefs.getString(KEY_ACTIVE_CONFIG, '');
      if (!this.configExists(activeConfig)) {
        activeConfig = this.configs.length > 0 ? this.configs[0].id : '';
        await services.prefs.setString(KEY_ACTIVE_CONFIG, activeConfig);
      }
      this.activeConfigId = activeConfig;

      this.sessions = await services.sessions.listSessions();
      if (this.sessions.length === 0) {
        const session = new Session();
        await services.sessions.insertSession(session);
        this.sessions = [session];
      }
      let activeSession = await services.prefs.getString(KEY_ACTIVE_SESSION, '');
      if (this.findSession(activeSession) === null) {
        activeSession = this.sessions[0].id;
        await services.prefs.setString(KEY_ACTIVE_SESSION, activeSession);
      }
      await this.loadMessages(activeSession);
      this.ready = true;
    } catch (err) {
      this.initError = errorMessage(err as Object);
    } finally {
      this.initializing = false;
    }
  }

  /**
   * 获取当前选中的模型配置。
   * @returns 模型配置，未配置时返回 null。
   */
  getActiveConfig(): ModelConfig | null {
    return this.findConfig(this.activeConfigId);
  }

  /**
   * 判断是否已配置可用模型。
   * @returns 存在当前配置时返回 true。
   */
  hasActiveConfig(): boolean {
    return this.getActiveConfig() !== null;
  }

  /**
   * 获取当前模型的展示名称。
   * @returns 展示名称。
   */
  getActiveConfigLabel(): string {
    const config = this.getActiveConfig();
    if (config === null) {
      return '未配置模型';
    }
    return config.name.length > 0 ? config.name : config.model;
  }

  /**
   * 新建会话并切换为当前会话。
   */
  async createSession(): Promise<void> {
    this.ensureNotRunning('正在生成回复，请先停止后再新建会话');
    this.ensureSessionIdle();
    this.sessionMutationInFlight = true;
    try {
      const services = this.requireServices();
      const session = new Session();
      await services.sessions.insertSession(session);
      this.sessions = [session].concat(this.sessions);
      this.messages = [];
      this.activeSessionId = session.id;
      this.errorText = '';
      this.messageVersion++;
      await services.prefs.setString(KEY_ACTIVE_SESSION, session.id);
    } finally {
      this.sessionMutationInFlight = false;
    }
  }

  /**
   * 切换当前会话并加载其消息。
   * @param sessionId 目标会话 ID。
   */
  async switchSession(sessionId: string): Promise<void> {
    this.ensureNotRunning('正在生成回复，请先停止后再切换会话');
    this.ensureSessionIdle();
    if (sessionId === this.activeSessionId) {
      return;
    }
    if (this.findSession(sessionId) === null) {
      throw new Error('会话不存在');
    }
    const services = this.requireServices();
    this.sessionMutationInFlight = true;
    try {
      await this.loadMessages(sessionId);
      this.errorText = '';
      await services.prefs.setString(KEY_ACTIVE_SESSION, sessionId);
    } finally {
      this.sessionMutationInFlight = false;
    }
  }

  /**
   * 重命名会话。
   * @param sessionId 会话 ID。
   * @param title 新标题。
   */
  async renameSession(sessionId: string, title: string): Promise<void> {
    this.ensureSessionIdle();
    const trimmed = title.trim();
    if (trimmed.length === 0) {
      throw new Error('会话标题不能为空');
    }
    const session = this.findSession(sessionId);
    if (session === null) {
      throw new Error('会话不存在');
    }
    const services = this.requireServices();
    this.sessionMutationInFlight = true;
    try {
      await services.sessions.updateSessionTitle(sessionId, trimmed);
      session.title = trimmed;
      this.sessions = this.sessions.slice();
    } finally {
      this.sessionMutationInFlight = false;
    }
  }

  /**
   * 删除会话；若删除的是当前会话则自动切换到下一个，必要时新建空会话。
   * @param sessionId 会话 ID。
   */
  async deleteSession(sessionId: string): Promise<void> {
    this.ensureNotRunning('正在生成回复，请先停止后再删除会话');
    this.ensureSessionIdle();
    const services = this.requireServices();
    if (this.findSession(sessionId) === null) {
      throw new Error('会话不存在');
    }
    this.sessionMutationInFlight = true;
    try {
      await this.persistChain;
      await services.sessions.deleteSession(sessionId);
      const remaining: Session[] = [];
      for (let i = 0; i < this.sessions.length; i++) {
        if (this.sessions[i].id !== sessionId) {
          remaining.push(this.sessions[i]);
        }
      }
      if (remaining.length === 0) {
        const session = new Session();
        await services.sessions.insertSession(session);
        remaining.push(session);
      }
      this.sessions = remaining;
      if (sessionId === this.activeSessionId) {
        const next = remaining[0];
        await this.loadMessages(next.id);
        await services.prefs.setString(KEY_ACTIVE_SESSION, next.id);
      }
    } finally {
      this.sessionMutationInFlight = false;
    }
  }

  /**
   * 新增或更新模型配置，可选地保存 API Key。
   * @param draft 配置草稿；已有配置需带原 ID。
   * @param apiKeyInput 新输入的 API Key，留空表示保留已保存的密钥。
   */
  async saveConfig(draft: ModelConfig, apiKeyInput: string): Promise<void> {
    const services = this.requireServices();
    const existing = this.findConfig(draft.id);
    const config = this.normalizeConfig(draft, existing);
    const trimmedKey = apiKeyInput.trim();
    if (trimmedKey.length > 0) {
      await services.secrets.save(config.id, trimmedKey);
    }
    try {
      await services.modelConfigs.saveConfig(config);
    } catch (err) {
      if (existing === null && trimmedKey.length > 0) {
        try {
          await services.secrets.deleteKey(config.id);
        } catch (cleanupErr) {
        }
      }
      throw err instanceof Error ? err : new Error(errorMessage(err as Object));
    }
    if (existing !== null) {
      const updated: ModelConfig[] = [];
      for (let i = 0; i < this.configs.length; i++) {
        updated.push(this.configs[i].id === config.id ? config : this.configs[i]);
      }
      this.configs = updated;
    } else {
      this.configs = this.configs.concat([config]);
    }
    if (this.findConfig(this.activeConfigId) === null) {
      this.activeConfigId = config.id;
      await services.prefs.setString(KEY_ACTIVE_CONFIG, config.id);
    }
  }

  /**
   * 删除模型配置及其密钥。
   * @param configId 配置 ID。
   */
  async deleteConfig(configId: string): Promise<void> {
    const services = this.requireServices();
    if (this.findConfig(configId) === null) {
      throw new Error('模型配置不存在');
    }
    await services.modelConfigs.deleteConfig(configId);
    try {
      await services.secrets.deleteKey(configId);
    } catch (err) {
    }
    const remaining: ModelConfig[] = [];
    for (let i = 0; i < this.configs.length; i++) {
      if (this.configs[i].id !== configId) {
        remaining.push(this.configs[i]);
      }
    }
    this.configs = remaining;
    if (this.activeConfigId === configId) {
      this.activeConfigId = remaining.length > 0 ? remaining[0].id : '';
      await services.prefs.setString(KEY_ACTIVE_CONFIG, this.activeConfigId);
    }
  }

  /**
   * 设置当前模型配置。
   * @param configId 配置 ID。
   */
  async setActiveConfig(configId: string): Promise<void> {
    const services = this.requireServices();
    if (this.findConfig(configId) === null) {
      throw new Error('模型配置不存在');
    }
    this.activeConfigId = configId;
    await services.prefs.setString(KEY_ACTIVE_CONFIG, configId);
  }

  /**
   * 使用表单草稿测试模型连通性；留空 API Key 时使用已保存的密钥。
   * @param draft 配置草稿。
   * @param apiKeyInput 表单输入的 API Key。
   * @returns 模型回复摘要。
   */
  async testConnectionDraft(draft: ModelConfig, apiKeyInput: string): Promise<string> {
    const services = this.requireServices();
    const existing = this.findConfig(draft.id);
    const config = this.normalizeConfig(draft, existing);
    let apiKey = apiKeyInput.trim();
    if (apiKey.length === 0 && draft.id.length > 0) {
      apiKey = await services.secrets.getKey(draft.id);
    }
    return services.llm.testConnection(config, apiKey);
  }

  /**
   * 发送用户消息并运行智能体，直到完成、失败或取消。
   * @param text 用户输入文本。
   */
  async sendMessage(text: string): Promise<void> {
    const services = this.requireServices();
    if (this.running) {
      throw new Error('正在生成回复，请先停止当前任务');
    }
    const content = text.trim();
    if (content.length === 0) {
      throw new Error('消息内容不能为空');
    }
    const config = this.getActiveConfig();
    if (config === null) {
      throw new Error('请先在“设置”中添加并启用模型配置');
    }
    const session = this.findSession(this.activeSessionId);
    if (session === null) {
      throw new Error('当前会话不存在');
    }
    const sessionId = session.id;
    const configSnapshot = config.clone();

    // 1) 同步占用运行名额，防止等待密钥读取期间重复提交
    this.running = true;
    this.streamingText = '';
    this.runningStatus = '思考中…';
    this.pendingConfirmation = null;
    const cancelToken = new CancelToken();
    this.cancelToken = cancelToken;
    try {
      let apiKey = '';
      try {
        apiKey = await services.secrets.getKey(configSnapshot.id);
      } catch (err) {
        throw err instanceof Error ? err : new Error(errorMessage(err as Object));
      }
      if (cancelToken.cancelled) {
        return;
      }

      // 2) 立即落库用户消息并更新会话标题
      const userMessage = new ChatMessage(MessageRole.USER, content);
      userMessage.sessionId = sessionId;
      this.messages = this.messages.concat([userMessage]);
      this.messageVersion++;
      this.errorText = '';
      if (session.title === DEFAULT_SESSION_TITLE) {
        session.title = content.length > SESSION_TITLE_MAX_LENGTH ?
          `${content.substring(0, SESSION_TITLE_MAX_LENGTH)}…` : content;
        this.sessions = this.sessions.slice();
        const title = session.title;
        this.enqueuePersist(() => services.sessions.updateSessionTitle(sessionId, title));
      }
      this.bumpSession(sessionId, userMessage.createdAt);
      this.enqueuePersist(() => services.sessions.appendMessage(userMessage));

      // 3) 按当前对话上下文动态选择工具并启动运行
      const tools = services.catalog.definitionsFor(this.buildToolSelectionQuery(content), 16);
      const systemPrompt = buildSystemPrompt(tools, new Date());
      const request = new AgentRunRequest(
        sessionId,
        configSnapshot,
        apiKey,
        this.messages.slice(),
        tools,
        systemPrompt,
        services.toolContext,
        new ControllerConfirmHandler(this),
        new ControllerEventListener(this),
        cancelToken
      );
      try {
        await services.runner.run(request);
      } catch (err) {
        this.errorText = errorMessage(err as Object);
      }
    } finally {
      this.resetRunState();
      await this.persistChain;
    }
  }

  /**
   * 组合最近对话内容作为工具选择查询，便于追问场景命中前文相关工具。
   * @param content 当前用户消息。
   * @returns 查询文本。
   */
  private buildToolSelectionQuery(content: string): string {
    const parts: string[] = [];
    const start = this.messages.length > 6 ? this.messages.length - 6 : 0;
    for (let i = start; i < this.messages.length; i++) {
      const message = this.messages[i];
      const text = message.content.trim();
      if (text.length > 0) {
        parts.push(text.length > 200 ? text.substring(0, 200) : text);
      }
      if (message.toolName.length > 0) {
        parts.push(message.toolName);
      }
      for (let j = 0; j < message.toolCalls.length; j++) {
        if (message.toolCalls[j].name.length > 0) {
          parts.push(message.toolCalls[j].name);
        }
      }
    }
    parts.push(content);
    const combined = parts.join('\n');
    return combined.length > 1200 ? combined.substring(combined.length - 1200) : combined;
  }

  /**
   * 停止当前生成任务，取消网络请求与待确认的工具调用。
   */
  stopRun(): void {
    const token = this.cancelToken;
    if (token !== null) {
      token.cancel();
    }
  }

  /**
   * 响应当前待确认的工具调用。
   * @param allowed 是否允许执行。
   */
  confirmPending(allowed: boolean): void {
    const resolver = this.confirmResolver;
    this.confirmResolver = null;
    this.pendingConfirmation = null;
    if (resolver !== null) {
      resolver(allowed);
    }
  }

  /**
   * 清除错误提示。
   */
  clearError(): void {
    this.errorText = '';
  }

  /**
   * 处理智能体运行事件，更新界面状态并持久化消息。
   * @param event 运行事件。
   */
  handleAgentEvent(event: AgentEvent): void {
    if (event.type === AgentEventType.ASSISTANT_DELTA) {
      this.streamingText += event.delta;
      return;
    }
    if (event.type === AgentEventType.ASSISTANT_COMPLETED || event.type === AgentEventType.ASSISTANT_INTERRUPTED) {
      this.streamingText = '';
      if (event.message !== null) {
        this.appendMessage(event.message);
      }
      this.runningStatus = event.type === AgentEventType.ASSISTANT_INTERRUPTED ? '' : '处理结果…';
      return;
    }
    if (event.type === AgentEventType.TOOL_CONFIRMATION_REQUESTED) {
      if (event.toolCall !== null) {
        this.pendingConfirmation = event.toolCall;
        this.runningStatus = `等待确认：${toolDisplayName(event.toolCall.name)}`;
      }
      return;
    }
    if (event.type === AgentEventType.TOOL_STARTED) {
      this.pendingConfirmation = null;
      if (event.toolCall !== null) {
        this.runningStatus = `正在执行：${toolDisplayName(event.toolCall.name)}`;
      }
      return;
    }
    if (event.type === AgentEventType.TOOL_COMPLETED) {
      this.pendingConfirmation = null;
      this.streamingText = '';
      if (event.message !== null) {
        this.appendMessage(event.message);
      }
      this.runningStatus = '正在继续思考…';
      return;
    }
    if (event.type === AgentEventType.RUN_COMPLETED) {
      this.streamingText = '';
      this.runningStatus = '';
      this.messageVersion++;
      return;
    }
    if (event.type === AgentEventType.RUN_FAILED) {
      this.streamingText = '';
      this.runningStatus = '';
      this.errorText = event.error;
      this.messageVersion++;
      return;
    }
    if (event.type === AgentEventType.RUN_CANCELLED) {
      this.streamingText = '';
      this.runningStatus = '';
      this.messageVersion++;
    }
  }

  /**
   * 请求用户确认工具调用，取消时自动拒绝。
   * @param toolCall 待确认的工具调用。
   * @param token 取消令牌。
   * @returns 是否允许执行。
   */
  requestConfirmation(toolCall: ToolCall, token: CancelToken): Promise<boolean> {
    return new Promise<boolean>((resolve: (allowed: boolean) => void) => {
      this.pendingConfirmation = toolCall;
      this.confirmResolver = (allowed: boolean) => {
        this.confirmResolver = null;
        this.pendingConfirmation = null;
        resolve(allowed);
      };
      token.onCancel(() => {
        const resolver = this.confirmResolver;
        this.confirmResolver = null;
        this.pendingConfirmation = null;
        if (resolver !== null) {
          resolver(false);
        }
      });
    });
  }

  /**
   * 重置当前运行状态。
   */
  private resetRunState(): void {
    this.running = false;
    this.streamingText = '';
    this.runningStatus = '';
    this.pendingConfirmation = null;
    this.confirmResolver = null;
    this.cancelToken = null;
    this.messageVersion++;
  }

  /**
   * 加载指定会话的消息并设为当前会话。
   * @param sessionId 会话 ID。
   */
  private async loadMessages(sessionId: string): Promise<void> {
    const services = this.requireServices();
    const messages = await services.sessions.listMessages(sessionId);
    this.messages = messages;
    this.activeSessionId = sessionId;
    this.messageVersion++;
  }

  /**
   * 追加消息到内存并排队持久化。
   * @param message 消息对象。
   */
  private appendMessage(message: ChatMessage): void {
    this.messages = this.messages.concat([message]);
    this.messageVersion++;
    this.bumpSession(message.sessionId, message.createdAt);
    const services = this.services;
    if (services !== null) {
      this.enqueuePersist(() => services.sessions.appendMessage(message));
    }
  }

  /**
   * 将持久化任务串行加入队列并捕获错误。
   * @param task 持久化任务。
   */
  private enqueuePersist(task: () => Promise<void>): void {
    this.persistChain = this.persistChain.then(() => task()).catch((err: Error) => {
      this.errorText = `保存数据失败：${err.message}`;
    });
  }

  /**
   * 更新会话活跃时间并将其移动到列表首位。
   * @param sessionId 会话 ID。
   * @param timestamp 最近活跃时间。
   */
  private bumpSession(sessionId: string, timestamp: number): void {
    const rest: Session[] = [];
    let target: Session | null = null;
    for (let i = 0; i < this.sessions.length; i++) {
      const session = this.sessions[i];
      if (session.id === sessionId) {
        session.updatedAt = timestamp;
        target = session;
      } else {
        rest.push(session);
      }
    }
    if (target !== null) {
      rest.unshift(target);
      this.sessions = rest;
    }
  }

  /**
   * 校验并规范化配置草稿。
   * @param draft 配置草稿。
   * @param existing 已有配置，新增时为 null。
   * @returns 规范化后的配置。
   */
  private normalizeConfig(draft: ModelConfig, existing: ModelConfig | null): ModelConfig {
    const baseUrl = draft.baseUrl.trim();
    if (!baseUrl.startsWith('http://') && !baseUrl.startsWith('https://')) {
      throw new Error('Base URL 需以 http:// 或 https:// 开头');
    }
    const model = draft.model.trim();
    if (model.length === 0) {
      throw new Error('模型名称不能为空');
    }
    if (!Number.isFinite(draft.temperature) || draft.temperature < 0 || draft.temperature > 2) {
      throw new Error('温度需为 0 到 2 之间的数字');
    }
    if (!Number.isInteger(draft.maxTokens) || draft.maxTokens <= 0 || draft.maxTokens > 200000) {
      throw new Error('最大输出 Token 需为不超过 200000 的正整数');
    }
    const name = draft.name.trim().length > 0 ? draft.name.trim() : model;
    const id = existing !== null ? existing.id : draft.id;
    const createdAt = existing !== null ? existing.createdAt : Date.now();
    return new ModelConfig(id, name, baseUrl, model, draft.temperature, draft.maxTokens, draft.streamEnabled,
      createdAt);
  }

  /**
   * 按 ID 查找会话。
   * @param sessionId 会话 ID。
   * @returns 会话或 null。
   */
  private findSession(sessionId: string): Session | null {
    for (let i = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === sessionId) {
        return this.sessions[i];
      }
    }
    return null;
  }

  /**
   * 按 ID 查找模型配置。
   * @param configId 配置 ID。
   * @returns 配置或 null。
   */
  private findConfig(configId: string): ModelConfig | null {
    if (configId.length === 0) {
      return null;
    }
    for (let i = 0; i < this.configs.length; i++) {
      if (this.configs[i].id === configId) {
        return this.configs[i];
      }
    }
    return null;
  }

  /**
   * 判断配置 ID 是否存在。
   * @param configId 配置 ID。
   * @returns 存在返回 true。
   */
  private configExists(configId: string): boolean {
    return this.findConfig(configId) !== null;
  }

  /**
   * 获取已初始化的依赖容器。
   * @returns 依赖容器。
   */
  private requireServices(): AppServices {
    if (this.services === null) {
      throw new Error('应用尚未初始化完成');
    }
    return this.services;
  }

  /**
   * 运行中禁止会话级变更操作。
   * @param message 错误信息。
   */
  private ensureNotRunning(message: string): void {
    if (this.running) {
      throw new Error(message);
    }
  }

  /**
   * 会话变更操作需要串行执行。
   */
  private ensureSessionIdle(): void {
    if (this.sessionMutationInFlight) {
      throw new Error('会话操作进行中，请稍候');
    }
  }
}

/**
 * 将智能体事件转发给控制器。
 */
class ControllerEventListener implements AgentEventListener {
  private controller: AgentController;

  constructor(controller: AgentController) {
    this.controller = controller;
  }

  onEvent(event: AgentEvent): void {
    this.controller.handleAgentEvent(event);
  }
}

/**
 * 将工具确认请求转发给控制器。
 */
class ControllerConfirmHandler implements ToolConfirmationHandler {
  private controller: AgentController;

  constructor(controller: AgentController) {
    this.controller = controller;
  }

  confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    return this.controller.requestConfirmation(toolCall, cancelToken);
  }
}
