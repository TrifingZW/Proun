import { errorMessage } from '../../common/CancelToken';
import { readString } from '../../common/JsonUtil';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

const PHONE_PATTERN: RegExp = /^\+?\d{3,20}$/;

/**
 * 清理号码中的空白与常见分隔符。
 * @param number 原始号码。
 * @returns 清理后的号码。
 */
export function normalizePhoneNumber(number: string): string {
  return number.replace(/[\s\-()]/g, '');
}

/**
 * 校验清理后的电话号码格式。
 * @param number 清理后的号码。
 * @returns 是否合法。
 */
export function isValidPhoneNumber(number: string): boolean {
  return PHONE_PATTERN.test(number);
}

/**
 * 拨打电话工具，拉起系统通话界面并由用户在系统界面确认拨出。
 */
export class CallPhoneTool implements AgentTool {
  readonly name: string = 'call_phone';
  readonly description: string = '拨打电话。会打开系统通话界面并填入号码，需要用户在系统界面中确认后才会真正拨出。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('telephony', 'core', false, true,
    ['打电话', '拨打', '呼叫', '电话', '打给', 'call']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const properties: Record<string, Object> = {};
    properties['number'] = propSchema('string', '要拨打的电话号码，可包含国际区号 + 与数字，3 到 20 位数字。');
    this.parameters = objectSchema(properties, ['number']);
  }

  /**
   * 校验号码并拉起系统通话界面。
   * @param args 模型生成的参数。
   * @param context 系统能力上下文。
   * @returns 调用结果。
   */
  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const raw = readString(args, 'number', '').trim();
    if (raw.length === 0) {
      return ToolResult.failure('缺少电话号码，请先向用户确认要拨打的号码');
    }
    const number = normalizePhoneNumber(raw);
    if (!isValidPhoneNumber(number)) {
      return ToolResult.failure('电话号码格式不正确，请提供 3 到 20 位数字，可包含国际区号 +');
    }
    try {
      const message = await context.telephony.openCall(number);
      return ToolResult.success(message);
    } catch (err) {
      return ToolResult.failure(`无法打开通话界面：${errorMessage(err as Object)}`);
    }
  }
}
