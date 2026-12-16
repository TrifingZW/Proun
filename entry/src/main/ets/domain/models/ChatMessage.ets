import { newId } from '../../common/Ids';
import { asRecord, parseJsonObject, readString } from '../../common/JsonUtil';

/**
 * 对话消息角色。
 */
export enum MessageRole {
  USER = 'user',
  ASSISTANT = 'assistant',
  TOOL = 'tool'
}

/**
 * 消息持久化状态。
 */
export enum MessageStatus {
  DONE = 'done',
  INTERRUPTED = 'interrupted',
  ERROR = 'error'
}

/**
 * 模型请求的一次工具调用。
 */
export class ToolCall {
  id: string;
  name: string;
  argumentsJson: string;

  constructor(id: string = '', name: string = '', argumentsJson: string = '') {
    this.id = id;
    this.name = name;
    this.argumentsJson = argumentsJson;
  }
}

/**
 * 会话中的一条消息，同时用于持久化与模型上下文。
 */
export class ChatMessage {
  id: string;
  sessionId: string = '';
  role: string;
  content: string;
  toolCalls: ToolCall[] = [];
  toolCallId: string = '';
  toolName: string = '';
  status: string = MessageStatus.DONE;
  createdAt: number;
  seq: number = 0;

  constructor(role: string, content: string = '') {
    this.id = newId('msg');
    this.role = role;
    this.content = content;
    this.createdAt = Date.now();
  }
}

/**
 * 序列化工具调用列表用于持久化。
 * @param toolCalls 工具调用列表。
 * @returns JSON 文本。
 */
export function serializeToolCalls(toolCalls: ToolCall[]): string {
  return JSON.stringify(toolCalls);
}

/**
 * 反序列化持久化的工具调用列表。
 * @param text JSON 文本。
 * @returns 工具调用列表，解析失败时返回空数组。
 */
export function parseToolCalls(text: string): ToolCall[] {
  if (text.length === 0) {
    return [];
  }
  try {
    const parsed: Object = JSON.parse(text) as Object;
    if (!Array.isArray(parsed)) {
      return [];
    }
    const items = parsed as Object[];
    const calls: ToolCall[] = [];
    for (let i = 0; i < items.length; i++) {
      const record = asRecord(items[i]);
      if (record === null) {
        continue;
      }
      const id = readString(record, 'id');
      const name = readString(record, 'name');
      const argumentsJson = readString(record, 'argumentsJson', '{}');
      if (name.length > 0) {
        calls.push(new ToolCall(id, name, argumentsJson));
      }
    }
    return calls;
  } catch (err) {
    return [];
  }
}
