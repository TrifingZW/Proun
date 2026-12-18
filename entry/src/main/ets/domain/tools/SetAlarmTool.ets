import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { enumPropSchema, objectSchema, propSchema, rangePropSchema } from './ToolSchema';

/**
 * 设闹钟工具，通过系统代理提醒在指定时间提醒用户。
 */
export class SetAlarmTool implements AgentTool {
  readonly name: string = 'set_alarm';
  readonly description: string = '在手机上设置闹钟提醒。支持一次性提醒或每天重复提醒；时间使用设备本地时间。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('time', 'core', false, false,
    ['闹钟', '提醒', '叫醒', '起床', '定时', 'alarm']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const properties: Record<string, Object> = {};
    properties['hour'] = rangePropSchema('integer', '小时，24 小时制，取值 0-23。', 0, 23);
    properties['minute'] = rangePropSchema('integer', '分钟，取值 0-59。', 0, 59);
    properties['dayOffset'] = rangePropSchema('integer',
      '距离今天的天数偏移：0 表示今天，1 表示明天，最多 7。不传时：若今天的该时间尚未过去则今天，否则明天。',
      0, 7);
    properties['repeat'] = enumPropSchema('重复方式："once" 仅提醒一次（默认），"daily" 每天重复。', ['once', 'daily']);
    properties['label'] = propSchema('string', '闹钟标签，例如“起床”“开会”，最多 40 个字符。');
    this.parameters = objectSchema(properties, ['hour', 'minute']);
  }

  /**
   * 校验参数并发布系统提醒。
   * @param args 模型生成的参数。
   * @param context 系统能力上下文。
   * @returns 发布结果。
   */
  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const hourValue = readField(args, 'hour');
    const minuteValue = readField(args, 'minute');
    if (typeof hourValue !== 'number' || !Number.isInteger(hourValue) || hourValue < 0 || hourValue > 23) {
      return ToolResult.failure('参数 hour 必须是 0 到 23 的整数');
    }
    if (typeof minuteValue !== 'number' || !Number.isInteger(minuteValue) || minuteValue < 0 || minuteValue > 59) {
      return ToolResult.failure('参数 minute 必须是 0 到 59 的整数');
    }

    let dayOffset = -1;
    const dayOffsetValue = readField(args, 'dayOffset');
    if (dayOffsetValue !== null) {
      if (typeof dayOffsetValue !== 'number' || !Number.isInteger(dayOffsetValue) ||
        dayOffsetValue < 0 || dayOffsetValue > 7) {
        return ToolResult.failure('参数 dayOffset 必须是 0 到 7 的整数');
      }
      dayOffset = dayOffsetValue;
    }

    const repeat = readString(args, 'repeat', 'once');
    if (repeat !== 'once' && repeat !== 'daily') {
      return ToolResult.failure('参数 repeat 只能是 "once" 或 "daily"');
    }

    const rawLabel = readString(args, 'label', '').trim();
    const label = rawLabel.length > 0 ? rawLabel.substring(0, 40) : '闹钟';

    try {
      const message = await context.reminders.scheduleAlarm(hourValue, minuteValue, dayOffset,
        repeat === 'daily', label);
      return ToolResult.success(message);
    } catch (err) {
      return ToolResult.failure(`设置闹钟失败：${errorMessage(err as Object)}`);
    }
  }
}
