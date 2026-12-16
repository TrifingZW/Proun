import { ChatMessage, MessageRole } from '../models/ChatMessage';

/**
 * 一组不可拆分的消息：普通消息单独成组，带工具调用的助手消息与其后续工具结果同组。
 */
class MessageGroup {
  messages: ChatMessage[];
  chars: number;

  constructor(message: ChatMessage) {
    this.messages = [message];
    this.chars = countMessageChars(message);
  }
}

/**
 * 估算单条消息占用的字符数。
 * @param message 消息。
 * @returns 字符数量。
 */
function countMessageChars(message: ChatMessage): number {
  let count = message.content.length;
  for (let i = 0; i < message.toolCalls.length; i++) {
    count += message.toolCalls[i].name.length + message.toolCalls[i].argumentsJson.length;
  }
  return count;
}

/**
 * 按字符预算裁剪历史消息，从最旧消息开始丢弃，且不拆散工具调用组。
 * @param messages 完整历史消息。
 * @param maxChars 历史消息字符预算；小于等于 0 表示不裁剪。
 * @returns 裁剪后的消息列表，至少保留最新一组消息。
 */
export function trimHistoryToBudget(messages: ChatMessage[], maxChars: number): ChatMessage[] {
  if (messages.length === 0) {
    return [];
  }
  const groups: MessageGroup[] = [];
  let index = 0;
  while (index < messages.length) {
    const message = messages[index];
    const group = new MessageGroup(message);
    let next = index + 1;
    if (message.role === MessageRole.ASSISTANT && message.toolCalls.length > 0) {
      while (next < messages.length && messages[next].role === MessageRole.TOOL) {
        group.messages.push(messages[next]);
        group.chars += countMessageChars(messages[next]);
        next++;
      }
    }
    groups.push(group);
    index = next;
  }

  let total = 0;
  for (let i = 0; i < groups.length; i++) {
    total += groups[i].chars;
  }
  let start = 0;
  if (maxChars > 0) {
    while (total > maxChars && start < groups.length - 1) {
      total -= groups[start].chars;
      start++;
    }
  }

  const result: ChatMessage[] = [];
  for (let i = start; i < groups.length; i++) {
    for (let j = 0; j < groups[i].messages.length; j++) {
      result.push(groups[i].messages[j]);
    }
  }
  return result;
}
