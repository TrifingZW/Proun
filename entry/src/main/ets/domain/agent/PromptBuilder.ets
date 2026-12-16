import { describeLocalNow } from '../../common/TimeFormat';
import { ToolDefinition } from '../models/ToolDefinition';

/**
 * 构建系统提示词，包含角色约束、工具说明与当前本地时间。
 * @param tools 已注册的工具定义。
 * @param now 当前本地时间。
 * @returns 系统提示词。
 */
export function buildSystemPrompt(tools: ToolDefinition[], now: Date): string {
  const lines: string[] = [];
  lines.push('你是 Proun，一个运行在鸿蒙手机上的行动智能体，负责把用户的意图转化为现实行动。');
  lines.push('');
  lines.push('行为准则：');
  lines.push('1. 当用户要求设置闹钟、拨打电话或发送短信时，必须调用对应工具，不能只口头声称已经执行。');
  lines.push('2. 工具返回的内容是事实依据。工具失败或用户拒绝时，如实告知用户，不要编造成功结果；用户拒绝后不要重复调用同一工具。');
  lines.push('3. 电话工具只会打开系统通话界面，短信工具只会打开系统编辑界面并携带短信内容，都需要用户在系统界面中确认；不要向用户声称电话已拨通或短信已发送。');
  lines.push('4. 缺少必要信息（例如电话号码、具体的闹钟时间）时，先向用户提问，不要猜测。');
  lines.push('5. 所有时间与日期都基于设备本地时间理解；调用工具时使用整数的小时、分钟与天数偏移。');
  lines.push('6. 使用与用户相同的语言回复，回答简洁清晰。');
  lines.push('');
  lines.push(`当前设备本地时间：${describeLocalNow(now)}`);
  lines.push('');
  lines.push('可用工具：');
  if (tools.length === 0) {
    lines.push('- 无');
  } else {
    for (let i = 0; i < tools.length; i++) {
      lines.push(`- ${tools[i].name}：${tools[i].description}`);
    }
  }
  return lines.join('\n');
}
