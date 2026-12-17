import { ToolDefinition, ToolResult } from '../models/ToolDefinition';
import { TaskGateway } from '../tasks/TaskGateway';

/**
 * 系统提醒能力网关，隔离鸿蒙 reminderAgentManager。
 */
export interface ReminderGateway {
  /**
   * 发布闹钟提醒。
   * @param hour 小时（0-23）。
   * @param minute 分钟（0-59）。
   * @param dayOffset 日期偏移；-1 表示自动选择今天或明天，0-7 表示明确偏移。
   * @param repeatDaily 是否每天重复。
   * @param label 闹钟标签。
   * @returns 面向模型的结果描述。
   */
  scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string>;
}

/**
 * 电话与短信能力网关，隔离鸿蒙系统界面调用。
 */
export interface TelephonyGateway {
  /**
   * 打开系统通话界面并显示号码。
   * @param number 已规范化的电话号码。
   * @returns 面向模型的结果描述。
   */
  openCall(number: string): Promise<string>;

  /**
   * 打开系统短信编辑界面并携带短信内容。
   * @param number 收件人号码。
   * @param message 短信内容。
   * @returns 面向模型的结果描述。
   */
  openSmsComposer(number: string, message: string): Promise<string>;
}

/**
 * 工具执行上下文，向领域工具注入时钟与系统能力。
 */
export interface ToolRunContext {
  /**
   * 当前时间戳（毫秒）。
   * @returns 毫秒时间戳。
   */
  now(): number;

  readonly reminders: ReminderGateway;
  readonly telephony: TelephonyGateway;
  readonly tasks: TaskGateway;
}

/**
 * 可供智能体调用的原生工具。
 */
export interface AgentTool {
  readonly name: string;
  readonly description: string;
  readonly parameters: Record<string, Object>;
  readonly requiresConfirmation: boolean;

  /**
   * 执行工具。
   * @param args 已解析的实参对象。
   * @param context 注入的系统能力上下文。
   * @returns 执行结果。
   */
  execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult>;
}

/**
 * 工具注册表，统一管理工具定义、查找与 schema 导出。
 */
export class ToolRegistry {
  private tools: Map<string, AgentTool> = new Map<string, AgentTool>();

  /**
   * 注册工具，同名覆盖。
   * @param tool 工具实现。
   */
  register(tool: AgentTool): void {
    this.tools.set(tool.name, tool);
  }

  /**
   * 按名称查找工具。
   * @param name 工具名。
   * @returns 工具实例或 null。
   */
  get(name: string): AgentTool | null {
    const tool = this.tools.get(name);
    return tool === undefined ? null : tool;
  }

  /**
   * 返回全部已注册工具。
   * @returns 工具列表。
   */
  list(): AgentTool[] {
    const result: AgentTool[] = [];
    this.tools.forEach((tool: AgentTool) => {
      result.push(tool);
    });
    return result;
  }

  /**
   * 导出供模型使用的工具定义。
   * @returns 工具定义列表。
   */
  definitions(): ToolDefinition[] {
    const result: ToolDefinition[] = [];
    this.tools.forEach((tool: AgentTool) => {
      result.push(new ToolDefinition(tool.name, tool.description, tool.parameters));
    });
    return result;
  }
}

/**
 * 获取工具的中文展示名。
 * @param name 工具名。
 * @returns 中文名称，未知工具返回原名。
 */
export function toolDisplayName(name: string): string {
  if (name === 'set_alarm') {
    return '设置闹钟';
  }
  if (name === 'call_phone') {
    return '拨打电话';
  }
  if (name === 'send_sms') {
    return '发送短信';
  }
  if (name === 'delegate_task') {
    return '创建委托任务';
  }
  if (name === 'watch_topic') {
    return '创建每日关注';
  }
  return name;
}
