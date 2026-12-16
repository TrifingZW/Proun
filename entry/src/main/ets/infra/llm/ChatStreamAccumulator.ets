import { asRecord, readArray, readField, readNumber, readRecord, readString } from '../../common/JsonUtil';
import { ToolCall } from '../../domain/models/ChatMessage';
import { LlmResponse } from './LlmClient';

/**
 * 流式响应中单个工具调用的累积状态。
 */
class PartialToolCall {
  index: number;
  id: string = '';
  name: string = '';
  argumentsText: string = '';

  constructor(index: number) {
    this.index = index;
  }
}

/**
 * 从响应体中提取错误描述。
 * @param payload 响应 JSON 对象。
 * @returns 错误描述，无错误返回空字符串。
 */
export function extractErrorFromPayload(payload: Record<string, Object>): string {
  const errorValue = readField(payload, 'error');
  if (typeof errorValue === 'string') {
    return errorValue;
  }
  const errorRecord = asRecord(errorValue);
  if (errorRecord !== null) {
    return readString(errorRecord, 'message', '模型接口返回错误');
  }
  return '';
}

/**
 * 累积 OpenAI 兼容流式响应中的文本与工具调用增量。
 */
export class ChatStreamAccumulator {
  private contentText: string = '';
  private toolCallMap: Map<number, PartialToolCall> = new Map<number, PartialToolCall>();
  private finishReasonText: string = '';

  /**
   * 消费一个流式 chunk。
   * @param payload chunk 的 JSON 对象。
   * @returns 本次新增的文本增量。
   */
  consumeChunk(payload: Record<string, Object>): string {
    const apiError = extractErrorFromPayload(payload);
    if (apiError.length > 0) {
      throw new Error(apiError);
    }
    const choices = readArray(payload, 'choices');
    if (choices.length === 0) {
      return '';
    }
    const choice = asRecord(choices[0]);
    if (choice === null) {
      return '';
    }
    const finishReason = readString(choice, 'finish_reason');
    if (finishReason.length > 0) {
      this.finishReasonText = finishReason;
    }
    const delta = readRecord(choice, 'delta');
    if (delta === null) {
      return '';
    }

    let contentDelta = '';
    const contentValue = readField(delta, 'content');
    if (typeof contentValue === 'string' && contentValue.length > 0) {
      contentDelta = contentValue;
      this.contentText += contentDelta;
    }

    const toolCallItems = readArray(delta, 'tool_calls');
    for (let i = 0; i < toolCallItems.length; i++) {
      const item = asRecord(toolCallItems[i]);
      if (item === null) {
        continue;
      }
      const index = readNumber(item, 'index', i);
      let partial = this.toolCallMap.get(index);
      if (partial === undefined) {
        partial = new PartialToolCall(index);
        this.toolCallMap.set(index, partial);
      }
      const callId = readString(item, 'id');
      if (callId.length > 0) {
        partial.id = callId;
      }
      const fn = readRecord(item, 'function');
      if (fn !== null) {
        const nameDelta = readString(fn, 'name');
        if (nameDelta.length > 0) {
          partial.name += nameDelta;
        }
        const argsDelta = readString(fn, 'arguments');
        if (argsDelta.length > 0) {
          partial.argumentsText += argsDelta;
        }
      }
    }
    return contentDelta;
  }

  /**
   * 当前已累积的完整文本。
   * @returns 文本内容。
   */
  getContent(): string {
    return this.contentText;
  }

  /**
   * 当前结束原因。
   * @returns finish_reason。
   */
  getFinishReason(): string {
    return this.finishReasonText;
  }

  /**
   * 是否已收到任意有效数据。
   * @returns 有数据返回 true。
   */
  hasData(): boolean {
    return this.contentText.length > 0 || this.toolCallMap.size > 0 || this.finishReasonText.length > 0;
  }

  /**
   * 将累积结果转为按 index 排序的工具调用列表。
   * @returns 工具调用列表。
   */
  toToolCalls(): ToolCall[] {
    const indexes: number[] = [];
    this.toolCallMap.forEach((_value: PartialToolCall, key: number) => {
      indexes.push(key);
    });
    indexes.sort((a: number, b: number) => a - b);
    const result: ToolCall[] = [];
    for (let i = 0; i < indexes.length; i++) {
      const partial = this.toolCallMap.get(indexes[i]) as PartialToolCall;
      if (partial.name.length === 0) {
        continue;
      }
      const id = partial.id.length > 0 ? partial.id : `call_${indexes[i]}`;
      const argumentsJson = partial.argumentsText.trim().length > 0 ? partial.argumentsText : '{}';
      result.push(new ToolCall(id, partial.name, argumentsJson));
    }
    return result;
  }
}

/**
 * 解析非流式的 Chat Completions 响应。
 * @param payload 响应 JSON 对象。
 * @returns 模型响应。
 */
export function parseCompletionResponse(payload: Record<string, Object>): LlmResponse {
  const apiError = extractErrorFromPayload(payload);
  if (apiError.length > 0) {
    throw new Error(apiError);
  }
  const choices = readArray(payload, 'choices');
  if (choices.length === 0) {
    throw new Error('模型响应缺少 choices');
  }
  const choice = asRecord(choices[0]);
  if (choice === null) {
    throw new Error('模型响应格式无效');
  }
  const message = readRecord(choice, 'message');
  if (message === null) {
    throw new Error('模型响应缺少 message');
  }
  const contentValue = readField(message, 'content');
  const content = typeof contentValue === 'string' ? contentValue : '';
  const toolCalls: ToolCall[] = [];
  const toolCallItems = readArray(message, 'tool_calls');
  for (let i = 0; i < toolCallItems.length; i++) {
    const item = asRecord(toolCallItems[i]);
    if (item === null) {
      continue;
    }
    const fn = readRecord(item, 'function');
    if (fn === null) {
      continue;
    }
    const name = readString(fn, 'name');
    if (name.length === 0) {
      continue;
    }
    const id = readString(item, 'id', `call_${i}`);
    const argumentsJson = readString(fn, 'arguments', '{}');
    toolCalls.push(new ToolCall(id, name, argumentsJson));
  }
  const response = new LlmResponse();
  response.content = content;
  response.toolCalls = toolCalls;
  response.finishReason = readString(choice, 'finish_reason');
  return response;
}
