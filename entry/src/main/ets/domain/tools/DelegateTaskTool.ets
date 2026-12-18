import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { ToolResult } from '../models/ToolDefinition';
import { TaskRule } from '../tasks/Task';
import { computeInitialDue, validateTaskRule } from '../tasks/TaskSchedule';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { enumPropSchema, objectSchema, propSchema, rangePropSchema } from './ToolSchema';

/**
 * 创建委托任务的内置工具：由模型在用户表达未来委托意图时调用。
 */
export class DelegateTaskTool implements AgentTool {
  readonly name: string = 'delegate_task';
  readonly description: string = '创建一个未来到点自动执行的委托任务。当用户希望 Proun 在未来某个时间自行处理一件事' +
    '（例如“明天早上 9 点帮我起草回复王总的邮件”“每周五下午 5 点提醒我给妈妈打电话并处理”）时调用；' +
    '不要用于普通即时对话或只需普通闹钟的请求。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('task', 'core', false, false,
    ['委托', '稍后', '明天', '定时任务', '提醒我', '到点', 'delegate']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const properties: Record<string, Object> = {};
    properties['goal'] = propSchema('string', '到点后 Proun 要执行的目标指令，描述清楚要做什么，最多 2000 个字符。');
    properties['repeat'] = enumPropSchema('触发方式："once" 仅执行一次，"daily" 每天，"weekly" 每周。',
      ['once', 'daily', 'weekly']);
    properties['hour'] = rangePropSchema('integer', '触发小时，24 小时制，取值 0-23。', 0, 23);
    properties['minute'] = rangePropSchema('integer', '触发分钟，取值 0-59。', 0, 59);
    properties['dayOffset'] = rangePropSchema('integer',
      'once 任务使用：今天起第几天触发，0 表示今天，1 表示明天，最多 365。不传时：今天的该时间未过则今天，否则明天。',
      0, 365);
    properties['weekday'] = rangePropSchema('integer',
      'weekly 任务必填：每周几触发，1 表示周一，7 表示周日。', 1, 7);
    this.parameters = objectSchema(properties, ['goal', 'repeat', 'hour', 'minute']);
  }

  /**
   * 校验参数并创建委托任务。
   * @param args 模型生成的参数。
   * @param context 系统能力上下文。
   * @returns 创建结果。
   */
  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const goal = readString(args, 'goal', '').trim();
    if (goal.length === 0) {
      return ToolResult.failure('缺少委托目标 goal，请说明到点后要 Proun 做什么');
    }
    if (goal.length > 2000) {
      return ToolResult.failure('委托目标过长，请控制在 2000 个字符以内');
    }
    const repeat = readString(args, 'repeat', '');
    const hourValue = readField(args, 'hour');
    const minuteValue = readField(args, 'minute');
    if (typeof hourValue !== 'number' || !Number.isInteger(hourValue)) {
      return ToolResult.failure('参数 hour 必须是整数');
    }
    if (typeof minuteValue !== 'number' || !Number.isInteger(minuteValue)) {
      return ToolResult.failure('参数 minute 必须是整数');
    }

    let dayOffset = -1;
    const dayOffsetValue = readField(args, 'dayOffset');
    if (dayOffsetValue !== null) {
      if (typeof dayOffsetValue !== 'number' || !Number.isInteger(dayOffsetValue)) {
        return ToolResult.failure('参数 dayOffset 必须是整数');
      }
      if (dayOffsetValue < 0 || dayOffsetValue > 365) {
        return ToolResult.failure('参数 dayOffset 必须在 0 到 365 之间');
      }
      dayOffset = dayOffsetValue;
    }

    let weekday = 0;
    const weekdayValue = readField(args, 'weekday');
    if (weekdayValue !== null) {
      if (typeof weekdayValue !== 'number' || !Number.isInteger(weekdayValue)) {
        return ToolResult.failure('参数 weekday 必须是整数');
      }
      if (weekdayValue < 1 || weekdayValue > 7) {
        return ToolResult.failure('参数 weekday 必须在 1 到 7 之间');
      }
      weekday = weekdayValue;
    }

    const rule = new TaskRule(repeat, hourValue, minuteValue, dayOffset, weekday);
    const validationError = validateTaskRule(rule);
    if (validationError.length > 0) {
      return ToolResult.failure(`委托规则不合法：${validationError}`);
    }
    const due = computeInitialDue(rule, context.now());
    if (due.error.length > 0) {
      return ToolResult.failure(due.error);
    }

    try {
      const message = await context.tasks.createTask(goal, rule);
      return ToolResult.success(message);
    } catch (err) {
      return ToolResult.failure(`创建委托任务失败：${errorMessage(err as Object)}`);
    }
  }
}
