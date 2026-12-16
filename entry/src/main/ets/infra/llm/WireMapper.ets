import { ChatMessage, MessageRole, ToolCall } from '../../domain/models/ChatMessage';
import { ToolDefinition } from '../../domain/models/ToolDefinition';
import { LlmRequest } from './LlmClient';

/**
 * 将领域消息转换为 OpenAI 兼容的 messages 数组。
 * @param systemPrompt 系统提示词。
 * @param messages 会话历史消息。
 * @returns 可直接序列化的消息对象数组。
 */
export function buildWireMessages(systemPrompt: string, messages: ChatMessage[]): Object[] {
  const result: Object[] = [];
  const systemMessage: Record<string, Object> = {};
  systemMessage['role'] = 'system';
  systemMessage['content'] = systemPrompt;
  result.push(systemMessage);

  for (let i = 0; i < messages.length; i++) {
    const message = messages[i];
    const record: Record<string, Object> = {};
    if (message.role === MessageRole.TOOL) {
      record['role'] = 'tool';
      record['content'] = message.content;
      record['tool_call_id'] = message.toolCallId;
      result.push(record);
      continue;
    }
    if (message.role === MessageRole.ASSISTANT) {
      record['role'] = 'assistant';
      record['content'] = message.content;
      if (message.toolCalls.length > 0) {
        record['tool_calls'] = buildWireToolCalls(message.toolCalls);
      }
      result.push(record);
      continue;
    }
    record['role'] = 'user';
    record['content'] = message.content;
    result.push(record);
  }
  return result;
}

/**
 * 将工具调用列表转换为协议结构。
 * @param toolCalls 工具调用列表。
 * @returns 协议工具调用数组。
 */
export function buildWireToolCalls(toolCalls: ToolCall[]): Object[] {
  const result: Object[] = [];
  for (let i = 0; i < toolCalls.length; i++) {
    const call = toolCalls[i];
    const fn: Record<string, Object> = {};
    fn['name'] = call.name;
    fn['arguments'] = call.argumentsJson.trim().length > 0 ? call.argumentsJson : '{}';
    const record: Record<string, Object> = {};
    record['id'] = call.id;
    record['type'] = 'function';
    record['function'] = fn;
    result.push(record);
  }
  return result;
}

/**
 * 将工具定义转换为协议 tools 数组。
 * @param tools 工具定义列表。
 * @returns 协议工具数组。
 */
export function buildWireTools(tools: ToolDefinition[]): Object[] {
  const result: Object[] = [];
  for (let i = 0; i < tools.length; i++) {
    const tool = tools[i];
    const fn: Record<string, Object> = {};
    fn['name'] = tool.name;
    fn['description'] = tool.description;
    fn['parameters'] = tool.parameters;
    const record: Record<string, Object> = {};
    record['type'] = 'function';
    record['function'] = fn;
    result.push(record);
  }
  return result;
}

/**
 * 构造 Chat Completions 请求体。
 * @param request 领域生成请求。
 * @param stream 是否启用流式响应。
 * @returns 请求体 JSON 对象。
 */
export function buildChatRequestBody(request: LlmRequest, stream: boolean): Record<string, Object> {
  const body: Record<string, Object> = {};
  body['model'] = request.config.model;
  body['messages'] = buildWireMessages(request.systemPrompt, request.messages);
  body['stream'] = stream;
  body['temperature'] = request.config.temperature;
  body['max_tokens'] = request.config.maxTokens;
  if (request.tools.length > 0) {
    body['tools'] = buildWireTools(request.tools);
    body['tool_choice'] = 'auto';
  }
  return body;
}

/**
 * 解析 apiKey 并构造请求头。
 * @param apiKey API Key，可为空以支持本地模型。
 * @param stream 是否请求事件流。
 * @returns 请求头映射。
 */
export function buildRequestHeaders(apiKey: string, stream: boolean): Record<string, string> {
  const headers: Record<string, string> = {};
  headers['Content-Type'] = 'application/json';
  headers['Accept'] = stream ? 'text/event-stream' : 'application/json';
  const trimmed = apiKey.trim();
  if (trimmed.length > 0) {
    headers['Authorization'] = `Bearer ${trimmed}`;
  }
  return headers;
}

/**
 * 规范化 Chat Completions 端点地址。
 * @param baseUrl 配置的基础地址。
 * @returns 完整请求地址。
 */
export function buildChatEndpoint(baseUrl: string): string {
  let trimmed = baseUrl.trim();
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  if (trimmed.endsWith('/chat/completions')) {
    return trimmed;
  }
  return `${trimmed}/chat/completions`;
}
