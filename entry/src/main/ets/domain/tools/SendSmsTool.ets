import { errorMessage } from '../../common/CancelToken';
import { readString } from '../../common/JsonUtil';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { isValidPhoneNumber, normalizePhoneNumber } from './CallPhoneTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

/**
 * 发送短信工具。受平台限制，仅打开系统短信编辑界面并携带内容，由用户手动发送。
 */
export class SendSmsTool implements AgentTool {
  readonly name: string = 'send_sms';
  readonly description: string = '发送短信。会打开系统短信编辑界面并携带收件人与内容；应用无法静默发送，必须由用户在系统界面中点击发送。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('telephony', 'core', false, true,
    ['短信', '发消息', '发送短信', 'sms', 'text']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const properties: Record<string, Object> = {};
    properties['number'] = propSchema('string', '收件人电话号码，3 到 20 位数字，可包含国际区号 +。');
    properties['message'] = propSchema('string', '短信内容，最多 500 个字符。');
    this.parameters = objectSchema(properties, ['number', 'message']);
  }

  /**
   * 校验参数并拉起系统短信编辑界面。
   * @param args 模型生成的参数。
   * @param context 系统能力上下文。
   * @returns 调用结果。
   */
  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const rawNumber = readString(args, 'number', '').trim();
    if (rawNumber.length === 0) {
      return ToolResult.failure('缺少收件人电话号码，请先向用户确认');
    }
    const number = normalizePhoneNumber(rawNumber);
    if (!isValidPhoneNumber(number)) {
      return ToolResult.failure('收件人电话号码格式不正确，请提供 3 到 20 位数字，可包含国际区号 +');
    }
    const message = readString(args, 'message', '').trim();
    if (message.length === 0) {
      return ToolResult.failure('缺少短信内容');
    }
    if (message.length > 500) {
      return ToolResult.failure('短信内容过长，请控制在 500 个字符以内');
    }
    try {
      const result = await context.telephony.openSmsComposer(number, message);
      return ToolResult.success(result);
    } catch (err) {
      return ToolResult.failure(`无法打开短信编辑界面：${errorMessage(err as Object)}`);
    }
  }
}
