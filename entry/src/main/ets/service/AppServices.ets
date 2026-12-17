import { common } from '@kit.AbilityKit';
import { AgentRunner } from '../domain/agent/AgentRunner';
import { Session, SessionKind } from '../domain/models/Session';
import { TaskRule } from '../domain/tasks/Task';
import { TaskGateway } from '../domain/tasks/TaskGateway';
import { WatchSpec } from '../domain/watch/WatchModels';
import { TaskScheduler } from '../domain/tasks/TaskPorts';
import { CallPhoneTool } from '../domain/tools/CallPhoneTool';
import { AgentTool, ToolRegistry, ToolRunContext } from '../domain/tools/AgentTool';
import { DelegateTaskTool } from '../domain/tools/DelegateTaskTool';
import {
  CancelLocalNotificationTool,
  CopyToClipboardTool,
  GetBatteryStatusTool,
  GetDeviceStatusTool,
  GetNetworkStatusTool,
  OpenUrlTool,
  ReadClipboardTool,
  SendLocalNotificationTool,
  SetKeepScreenOnTool,
  VibrateTool
} from '../domain/tools/DeviceTools';
import {
  CreateNoteTool,
  DeleteNoteTool,
  ListNotesTool,
  ReadNoteTool,
  SearchNotesTool,
  UpdateNoteTool
} from '../domain/tools/NoteTools';
import { SendSmsTool } from '../domain/tools/SendSmsTool';
import { SetAlarmTool } from '../domain/tools/SetAlarmTool';
import {
  CancelTaskTool,
  DeleteTaskTool,
  GetTaskResultTool,
  ListTasksTool,
  RetryTaskTool,
  RunTaskNowTool
} from '../domain/tools/TaskControlTools';
import {
  CalculateDatetimeTool,
  CalculateTool,
  ConvertUnitsTool,
  GetCurrentTimeTool
} from '../domain/tools/TimeTools';
import { ToolCatalog } from '../domain/tools/ToolCatalog';
import { ToolPack } from '../domain/tools/ToolPack';
import { WatchTopicTool } from '../domain/tools/WatchTopicTool';
import { FetchFeedTool, WebFetchTool, WebSearchTool } from '../domain/tools/WebTools';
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

    this.tools = new ToolRegistry();
    this.taskTools = new ToolRegistry();
    const alarmTool = new SetAlarmTool();
    const phoneTool = new CallPhoneTool();
    const smsTool = new SendSmsTool();
    const delegateTool = new DelegateTaskTool();
    const watchTool = new WatchTopicTool();
    const taskControlTools: AgentTool[] = [
      new ListTasksTool(),
      new GetTaskResultTool(),
      new CancelTaskTool(),
      new RunTaskNowTool(),
      new RetryTaskTool(),
      new DeleteTaskTool()
    ];
    const timeTools: AgentTool[] = [
      new GetCurrentTimeTool(),
      new CalculateDatetimeTool(),
      new CalculateTool(),
      new ConvertUnitsTool()
    ];
    const deviceTools: AgentTool[] = [
      new GetDeviceStatusTool(),
      new GetBatteryStatusTool(),
      new GetNetworkStatusTool(),
      new VibrateTool(),
      new SetKeepScreenOnTool(),
      new CopyToClipboardTool(),
      new ReadClipboardTool(),
      new SendLocalNotificationTool(),
      new CancelLocalNotificationTool(),
      new OpenUrlTool()
    ];
    const noteTools: AgentTool[] = [
      new CreateNoteTool(),
      new ListNotesTool(),
      new SearchNotesTool(),
      new ReadNoteTool(),
      new UpdateNoteTool(),
      new DeleteNoteTool()
    ];
    const webTools: AgentTool[] = [
      new WebSearchTool(),
      new WebFetchTool(),
      new FetchFeedTool()
    ];
    const allTools: AgentTool[] = [alarmTool, phoneTool, smsTool, delegateTool, watchTool];
    for (let i = 0; i < taskControlTools.length; i++) {
      allTools.push(taskControlTools[i]);
    }
    for (let i = 0; i < timeTools.length; i++) {
      allTools.push(timeTools[i]);
    }
    for (let i = 0; i < deviceTools.length; i++) {
      allTools.push(deviceTools[i]);
    }
    for (let i = 0; i < noteTools.length; i++) {
      allTools.push(noteTools[i]);
    }
    for (let i = 0; i < webTools.length; i++) {
      allTools.push(webTools[i]);
    }
    for (let i = 0; i < allTools.length; i++) {
      this.tools.register(allTools[i]);
    }
    this.catalog = new ToolCatalog([
      new ToolPack('core', '核心', '系统提醒、电话、短信、委托任务与每日关注。', true,
        ['闹钟', '电话', '短信', '委托', '关注', '提醒'],
        [alarmTool, phoneTool, smsTool, delegateTool, watchTool]),
      new ToolPack('tasks', '任务管理', '查询、取消、立即执行、重试与删除委托和关注任务。', true,
        ['任务', '委托', '关注', '取消', '删除', '重试', '立即执行', '运行', '状态', '结果', '任务列表', '任务结果', '摘要'],
        taskControlTools),
      new ToolPack('time', '时间与计算', '当前时间、日期计算、算术计算与单位换算。', true,
        ['时间', '日期', '几点', '几号', '星期', '计算', '算一下', '换算', '单位', '多少', '日历'],
        timeTools),
      new ToolPack('device', '设备与系统', '设备状态、电量、网络、振动、剪贴板、通知、屏幕常亮与打开链接。', true,
        ['设备', '手机', '电量', '电池', '充电', '网络', 'wifi', '剪贴板', '复制', '粘贴', '震动', '振动',
          '通知', '屏幕', '常亮', '存储', '打开链接', '打开网址', '浏览器', '系统'],
        deviceTools),
      new ToolPack('notes', '本地笔记', '创建、查看、搜索、编辑与删除本地笔记。', true,
        ['笔记', '记一下', '备忘', '记录', '保存下来', 'note'],
        noteTools),
      new ToolPack('web', '网页与订阅', '搜索网页/新闻、抓取网页正文与读取 RSS/Atom/JSON Feed。', true,
        ['搜索', '搜一下', '查一下', '网上', '网页', '网站', '新闻', '资讯', '冲浪', 'rss', 'feed', '订阅',
          '抓取', 'fetch', 'search', 'web'],
        webTools)
    ]);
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
      createTaskSession, deleteTaskSession, () => Date.now(), searchConfigured, this.watch);

    const noteRepository = new NoteRepository(database);
    const permissionGateway = new HarmonyPermissionGateway(context);
    const deviceGateway = new HarmonyDeviceGateway(context);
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
