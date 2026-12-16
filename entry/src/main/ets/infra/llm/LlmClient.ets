import { CancelToken } from '../../common/CancelToken';
import { ChatMessage, ToolCall } from '../../domain/models/ChatMessage';
import { ModelConfig } from '../../domain/models/ModelConfig';
import { ToolDefinition } from '../../domain/models/ToolDefinition';

/**
 * 一次模型生成请求。
 */
export class LlmRequest {
  config: ModelConfig;
  apiKey: string;
  systemPrompt: string;
  messages: ChatMessage[];
  tools: ToolDefinition[];

  constructor(config: ModelConfig, apiKey: string, systemPrompt: string, messages: ChatMessage[],
    tools: ToolDefinition[]) {
    this.config = config;
    this.apiKey = apiKey;
    this.systemPrompt = systemPrompt;
    this.messages = messages;
    this.tools = tools;
  }
}

/**
 * 模型生成结果。
 */
export class LlmResponse {
  content: string = '';
  toolCalls: ToolCall[] = [];
  finishReason: string = '';
}

/**
 * 流式文本增量监听器。
 */
export interface LlmStreamListener {
  onTextDelta(delta: string): void;
}

/**
 * 以回调函数实现的流式监听器。
 */
export class CallbackStreamListener implements LlmStreamListener {
  private callback: (delta: string) => void;

  constructor(callback: (delta: string) => void) {
    this.callback = callback;
  }

  onTextDelta(delta: string): void {
    this.callback(delta);
  }
}

/**
 * 模型客户端接口，屏蔽具体协议与网络实现。
 */
export interface LlmClient {
  /**
   * 生成一次回复，支持流式文本与工具调用。
   * @param request 生成请求。
   * @param listener 文本增量监听器。
   * @param cancelToken 取消令牌。
   * @returns 完整响应。
   */
  generate(request: LlmRequest, listener: LlmStreamListener, cancelToken: CancelToken): Promise<LlmResponse>;

  /**
   * 测试配置连通性。
   * @param config 模型配置。
   * @param apiKey API Key。
   * @returns 模型回复摘要。
   */
  testConnection(config: ModelConfig, apiKey: string): Promise<string>;
}
