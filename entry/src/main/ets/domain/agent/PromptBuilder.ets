import { describeLocalNowEnglish } from '../../common/TimeFormat';
import { ToolDefinition } from '../models/ToolDefinition';
import {
  AGENT_CONSTRAINTS_PROMPT,
  AGENT_CONSTRAINTS_TITLE,
  AGENT_IDENTITY_PROMPT,
  AGENT_LOCAL_TIME_LABEL,
  AGENT_NO_TOOLS,
  AGENT_PRINCIPLES_PROMPT,
  AGENT_PRINCIPLES_TITLE,
  AGENT_SCHEDULING_PROMPT,
  AGENT_SCHEDULING_TITLE,
  AGENT_STYLE_PROMPT,
  AGENT_STYLE_TITLE,
  AGENT_TIME_RULES_PROMPT,
  AGENT_TIME_RULES_TITLE,
  AGENT_TOOLS_NOTE,
  AGENT_TOOLS_TITLE
} from '../prompts/AgentPrompts';

/**
 * 构建系统提示词，包含角色约束、工具说明与当前本地时间。
 * @param tools 已注册的工具定义。
 * @param now 当前本地时间。
 * @returns 系统提示词。
 */
export function buildSystemPrompt(tools: ToolDefinition[], now: Date): string {
  const lines: string[] = [];
  lines.push(AGENT_IDENTITY_PROMPT);
  lines.push('');
  lines.push(`## ${AGENT_PRINCIPLES_TITLE}`);
  lines.push(AGENT_PRINCIPLES_PROMPT);
  lines.push('');
  lines.push(`## ${AGENT_CONSTRAINTS_TITLE}`);
  lines.push(AGENT_CONSTRAINTS_PROMPT);
  lines.push('');
  lines.push(`## ${AGENT_TIME_RULES_TITLE}`);
  lines.push(AGENT_TIME_RULES_PROMPT);
  lines.push('');
  lines.push(`## ${AGENT_SCHEDULING_TITLE}`);
  lines.push(AGENT_SCHEDULING_PROMPT);
  lines.push('');
  lines.push(`## ${AGENT_STYLE_TITLE}`);
  lines.push(AGENT_STYLE_PROMPT);
  lines.push('');
  lines.push(`${AGENT_LOCAL_TIME_LABEL} ${describeLocalNowEnglish(now)}`);
  lines.push('');
  lines.push(`## ${AGENT_TOOLS_TITLE}`);
  lines.push(AGENT_TOOLS_NOTE);
  if (tools.length === 0) {
    lines.push(AGENT_NO_TOOLS);
  } else {
    for (let i = 0; i < tools.length; i++) {
      lines.push(`- ${tools[i].name}: ${tools[i].description}`);
    }
  }
  return lines.join('\n');
}
