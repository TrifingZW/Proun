/**
 * 委托任务提示词模板。
 */

/**
 * 构造委托任务执行的附加系统提示词段落。
 * @param goal 委托目标。
 * @param schedule 触发规则描述。
 * @returns 附加系统提示词段落。
 */
export function buildTaskSystemPromptSection(goal: string, schedule: string): string {
  return '## Delegated task execution\n' +
    'You are running a delegated task that was scheduled earlier in this conversation. ' +
    'This turn starts automatically; no new user message is waiting for you.\n' +
    `Task goal: ${goal}\n` +
    `Schedule: ${schedule}\n` +
    'Execution rules:\n' +
    '- Start on the goal now. Do not ask the user to restate it or promise to do it later.\n' +
    '- Call the tools needed to make real progress, then report the concrete outcome.\n' +
    '- Use the conversation history for context and do not repeat actions already completed.\n' +
    '- If a tool requires user confirmation, the system pauses this run and resumes after the user decides. ' +
    'While paused, do not claim the pending action has happened.\n' +
    '- If the goal is blocked by missing information, a tool failure, or an unavailable capability, ' +
    'stop and state exactly what is blocked. Never fabricate completion.';
}

/**
 * 构造委托任务自动执行时的触发消息。
 * @param goal 委托目标。
 * @param schedule 触发规则描述。
 * @param triggeredAt 本次触发时间。
 * @returns 触发消息正文。
 */
export function buildTaskTriggerMessage(goal: string, schedule: string, triggeredAt: string): string {
  return 'A delegated task is due now.\n' +
    `Goal: ${goal}\n` +
    `Schedule: ${schedule}\n` +
    `Triggered at: ${triggeredAt}\n` +
    'Begin work on the goal immediately and report what actually happened.';
}
