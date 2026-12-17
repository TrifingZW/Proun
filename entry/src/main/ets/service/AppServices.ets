import { common } from '@kit.AbilityKit';
import { AgentRunner } from '../domain/agent/AgentRunner';
import { Session, SessionKind } from '../domain/models/Session';
import { TaskRule } from '../domain/tasks/Task';
import { TaskGateway } from '../domain/tasks/TaskGateway';
import { WatchSpec } from '../domain/watch/WatchModels';
import { TaskScheduler } from '../domain/tasks/TaskPorts';
import { ToolRegistry, ToolRunContext } from '../domain/tools/AgentTool';
import { ToolCatalog } from '../domain/tools/ToolCatalog';
import { ToolSuite } from '../domain/tools/ToolSuite';
import { DefaultToolRunContext } from '../infra/platform/HarmonyGateways';
import { HarmonyDeviceGateway } from '../infra/platform/HarmonyDeviceGateway';
import { HarmonyPermissionGateway } from '../infra/platform/HarmonyPermissionGateway';
import { NoteRepository } from '../infra/storage/NoteRepository';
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

  async listTasksSummary(): Promise<string> {
    throw new Error('后台任务不能查询任务列表');
  }

  async getTaskResultSummary(taskId: string): Promise<string> {
    throw new Error('后台任务不能查询任务结果');
  }

  async cancelTask(taskId: string): Promise<void> {
    throw new Error('后台任务不能取消任务');
  }

  async runNow(taskId: string): Promise<void> {
    throw new Error('后台任务不能立即执行任务');
  }

  async retryTask(taskId: string): Promise<void> {
    throw new Error('后台任务不能重试任务');
  }

  async deleteTask(taskId: string): Promise<void> {
    throw new Error('后台任务不能删除任务');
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
  readonly catalog: ToolCatalog;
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

    const suite = new ToolSuite();
    this.tools = new ToolRegistry();
    for (let i = 0; i < suite.allTools.length; i++) {
      this.tools.register(suite.allTools[i]);
    }
    this.catalog = suite.catalog;
    this.taskTools = suite.taskTools;

    this.taskScheduler = new HarmonyTaskScheduler(context);

    // 1) 关注任务依赖：受控 HTTP、Feed/搜索网关、模型解析与执行器
    const httpFetcher = new HarmonyHttpFetcher();
    const feedGateway = new HarmonyFeedGateway(httpFetcher);
    this.searchConfig = new SearchConfigStore(this.prefs, this.secrets);
    this.searchGateway = new HarmonySearchGateway(httpFetcher, this.searchConfig);
    const modelResolver = new TaskModelResolver(this.modelConfigs, this.secrets, this.prefs);
    const watchExecutor = new WatchExecutor(this.llm, modelResolver, feedGateway, this.searchGateway, this.watch);
    const noteRepository = new NoteRepository(database);
    const permissionGateway = new HarmonyPermissionGateway(context);
    const deviceGateway = new HarmonyDeviceGateway(context);
    const taskToolContext: ToolRunContext = new DefaultToolRunContext(context, new UnsupportedTaskGateway(),
      deviceGateway, noteRepository, this.searchGateway, feedGateway, permissionGateway);
    this.taskExecutor = new TaskExecutor(this.llm, this.taskTools, taskToolContext, this.sessions,
      this.modelConfigs, this.secrets, this.prefs);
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
      createTaskSession, deleteTaskSession, () => Date.now(), searchConfigured, this.watch);

    this.toolContext = new DefaultToolRunContext(context, this.taskService, deviceGateway,
      noteRepository, this.searchGateway, feedGateway, permissionGateway);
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
