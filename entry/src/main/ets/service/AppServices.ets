import { common } from '@kit.AbilityKit';
import { AgentRunner } from '../domain/agent/AgentRunner';
import { CallPhoneTool } from '../domain/tools/CallPhoneTool';
import { ToolRegistry, ToolRunContext } from '../domain/tools/AgentTool';
import { SendSmsTool } from '../domain/tools/SendSmsTool';
import { SetAlarmTool } from '../domain/tools/SetAlarmTool';
import { DefaultToolRunContext } from '../infra/platform/HarmonyGateways';
import { OpenAiClient } from '../infra/llm/OpenAiClient';
import { LlmClient } from '../infra/llm/LlmClient';
import { AppPreferences } from '../infra/storage/AppPreferences';
import { Database } from '../infra/storage/Database';
import { ModelConfigRepository } from '../infra/storage/ModelConfigRepository';
import { SecretStore } from '../infra/storage/SecretStore';
import { SessionRepository } from '../infra/storage/SessionRepository';

const MAX_AGENT_STEPS: number = 8;

/**
 * 应用依赖容器，集中构造并对外提供仓储、模型客户端、工具注册表与智能体运行器。
 */
export class AppServices {
  readonly database: Database;
  readonly prefs: AppPreferences;
  readonly secrets: SecretStore;
  readonly sessions: SessionRepository;
  readonly modelConfigs: ModelConfigRepository;
  readonly llm: LlmClient;
  readonly tools: ToolRegistry;
  readonly runner: AgentRunner;
  readonly toolContext: ToolRunContext;

  private constructor(context: common.UIAbilityContext, database: Database, prefs: AppPreferences) {
    this.database = database;
    this.prefs = prefs;
    this.secrets = new SecretStore();
    this.sessions = new SessionRepository(database);
    this.modelConfigs = new ModelConfigRepository(database);
    this.llm = new OpenAiClient();
    this.tools = new ToolRegistry();
    this.tools.register(new SetAlarmTool());
    this.tools.register(new CallPhoneTool());
    this.tools.register(new SendSmsTool());
    this.runner = new AgentRunner(this.llm, this.tools, MAX_AGENT_STEPS);
    this.toolContext = new DefaultToolRunContext(context);
  }

  /**
   * 初始化数据库与偏好存储并构造依赖容器。
   * @param context UIAbility 上下文。
   * @returns 依赖容器实例。
   */
  static async create(context: common.UIAbilityContext): Promise<AppServices> {
    const database = await Database.open(context);
    const prefs = await AppPreferences.open(context);
    const services = new AppServices(context, database, prefs);
    return services;
  }
}
