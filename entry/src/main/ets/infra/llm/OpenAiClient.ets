import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { CancelToken, CancelledError, errorMessage } from '../../common/CancelToken';
import { parseJsonObject, readField, tryParseJsonObject } from '../../common/JsonUtil';
import { ChatMessage, MessageRole } from '../../domain/models/ChatMessage';
import { ModelConfig } from '../../domain/models/ModelConfig';
import { CONNECTION_TEST_SYSTEM_PROMPT, CONNECTION_TEST_USER_MESSAGE } from '../../domain/prompts/ConnectionPrompts';
import { ChatStreamAccumulator, extractErrorFromPayload, parseCompletionResponse } from './ChatStreamAccumulator';
import { CallbackStreamListener, LlmClient, LlmRequest, LlmResponse, LlmStreamListener } from './LlmClient';
import { buildChatEndpoint, buildChatRequestBody, buildRequestHeaders } from './WireMapper';
import { SseParser } from './SseParser';

const CONNECT_TIMEOUT_MS: number = 30000;
const READ_TIMEOUT_MS: number = 120000;

/**
 * 从 HTTP 错误响应体中提取可读错误信息。
 * @param raw 原始响应文本。
 * @returns 错误描述。
 */
export function extractApiErrorText(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed.length === 0) {
    return '请求失败，响应为空';
  }
  const payload = tryParseJsonObject(trimmed);
  if (payload !== null) {
    const fromField = extractErrorFromPayload(payload);
    if (fromField.length > 0) {
      return fromField;
    }
    const message = readField(payload, 'message');
    if (typeof message === 'string' && message.length > 0) {
      return message;
    }
  }
  return trimmed.length > 300 ? `${trimmed.substring(0, 300)}…` : trimmed;
}

/**
 * OpenAI 兼容 Chat Completions 客户端，基于鸿蒙 HTTP 模块实现流式与非流式调用。
 */
export class OpenAiClient implements LlmClient {
  /**
   * 生成一次模型回复。
   * @param request 生成请求。
   * @param listener 文本增量监听器。
   * @param cancelToken 取消令牌。
   * @returns 完整响应。
   */
  async generate(request: LlmRequest, listener: LlmStreamListener,
    cancelToken: CancelToken): Promise<LlmResponse> {
    cancelToken.throwIfCancelled();
    if (request.config.baseUrl.trim().length === 0) {
      throw new Error('模型配置缺少 Base URL');
    }
    if (request.config.model.trim().length === 0) {
      throw new Error('模型配置缺少模型名称');
    }
    const url = buildChatEndpoint(request.config.baseUrl);
    const headers = buildRequestHeaders(request.apiKey, request.config.streamEnabled);
    const body = buildChatRequestBody(request, request.config.streamEnabled);
    if (request.config.streamEnabled) {
      return this.generateStream(url, headers, body, listener, cancelToken);
    }
    return this.generateOnce(url, headers, body, cancelToken);
  }

  /**
   * 测试模型配置连通性，使用一次非流式最小请求。
   * @param config 模型配置。
   * @param apiKey API Key。
   * @returns 模型回复摘要。
   */
  async testConnection(config: ModelConfig, apiKey: string): Promise<string> {
    const testConfig = config.clone();
    testConfig.streamEnabled = false;
    const message = new ChatMessage(MessageRole.USER, CONNECTION_TEST_USER_MESSAGE);
    const request = new LlmRequest(testConfig, apiKey, CONNECTION_TEST_SYSTEM_PROMPT, [message], []);
    const listener = new CallbackStreamListener((_delta: string) => {
    });
    const response = await this.generate(request, listener, new CancelToken());
    const content = response.content.trim();
    if (content.length > 0) {
      return content;
    }
    if (response.toolCalls.length > 0) {
      return '连接成功（模型返回了工具调用）';
    }
    return '连接成功（模型返回空响应）';
  }

  /**
   * 发起非流式请求。
   * @param url 请求地址。
   * @param headers 请求头。
   * @param body 请求体。
   * @param cancelToken 取消令牌。
   * @returns 模型响应。
   */
  private async generateOnce(url: string, headers: Record<string, string>, body: Record<string, Object>,
    cancelToken: CancelToken): Promise<LlmResponse> {
    const httpRequest = http.createHttp();
    cancelToken.onCancel(() => {
      try {
        httpRequest.destroy();
      } catch (err) {
      }
    });
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false
      };
      const response = await httpRequest.request(url, options);
      if (cancelToken.cancelled) {
        throw new CancelledError();
      }
      const code = Number(response.responseCode);
      const raw = typeof response.result === 'string' ? response.result : '';
      if (code < 200 || code >= 300) {
        throw new Error(`HTTP ${code}: ${extractApiErrorText(raw)}`);
      }
      return parseCompletionResponse(parseJsonObject(raw));
    } catch (err) {
      if (cancelToken.cancelled) {
        throw new CancelledError();
      }
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(errorMessage(err as Object));
    } finally {
      try {
        httpRequest.destroy();
      } catch (err) {
      }
    }
  }

  /**
   * 发起流式请求并解析 SSE，兼容服务端忽略 stream 参数直接返回 JSON 的情况。
   * @param url 请求地址。
   * @param headers 请求头。
   * @param body 请求体。
   * @param listener 文本增量监听器。
   * @param cancelToken 取消令牌。
   * @returns 模型响应。
   */
  private generateStream(url: string, headers: Record<string, string>, body: Record<string, Object>,
    listener: LlmStreamListener, cancelToken: CancelToken): Promise<LlmResponse> {
    return new Promise<LlmResponse>((resolve: (value: LlmResponse) => void, reject: (reason: Object) => void) => {
      const httpRequest = http.createHttp();
      const decoder = util.TextDecoder.create('utf-8');
      const parser = new SseParser();
      const accumulator = new ChatStreamAccumulator();
      let rawText = '';
      let requestDone = false;
      let dataEnded = false;
      let responseCode = 0;
      let settled = false;
      let fatalError: Error | null = null;

      const cleanup = (): void => {
        try {
          httpRequest.off('dataReceive');
          httpRequest.off('dataEnd');
          httpRequest.destroy();
        } catch (err) {
        }
      };

      const settle = (response: LlmResponse | null, error: Object | null): void => {
        if (settled) {
          return;
        }
        settled = true;
        cleanup();
        if (error !== null) {
          reject(error);
        } else if (response !== null) {
          resolve(response);
        }
      };

      const handlePayload = (payloadText: string): void => {
        if (payloadText === '[DONE]') {
          return;
        }
        const payload = parseJsonObject(payloadText);
        const delta = accumulator.consumeChunk(payload);
        if (delta.length > 0) {
          listener.onTextDelta(delta);
        }
      };

      const handlePayloads = (payloads: string[]): void => {
        for (let i = 0; i < payloads.length; i++) {
          try {
            handlePayload(payloads[i]);
          } catch (err) {
            if (fatalError === null) {
              fatalError = err instanceof Error ? err : new Error(errorMessage(err as Object));
            }
          }
        }
      };

      const completeIfReady = (): void => {
        if (settled) {
          return;
        }
        if (cancelToken.cancelled) {
          settle(null, new CancelledError());
          return;
        }
        if (fatalError !== null) {
          settle(null, fatalError);
          return;
        }
        if (!requestDone || !dataEnded) {
          return;
        }
        if (responseCode < 200 || responseCode >= 300) {
          settle(null, new Error(`HTTP ${responseCode}: ${extractApiErrorText(rawText)}`));
          return;
        }
        const tail = decoder.decodeToString(new Uint8Array(0), { stream: false });
        if (tail.length > 0) {
          rawText += tail;
          handlePayloads(parser.push(tail));
        }
        handlePayloads(parser.finish());
        if (fatalError !== null) {
          settle(null, fatalError);
          return;
        }
        const trimmedRaw = rawText.trim();
        if (!accumulator.hasData() && trimmedRaw.startsWith('{')) {
          try {
            settle(parseCompletionResponse(parseJsonObject(trimmedRaw)), null);
          } catch (err) {
            settle(null, err instanceof Error ? err : new Error(errorMessage(err as Object)));
          }
          return;
        }
        const response = new LlmResponse();
        response.content = accumulator.getContent();
        response.toolCalls = accumulator.toToolCalls();
        response.finishReason = accumulator.getFinishReason();
        settle(response, null);
      };

      httpRequest.on('dataReceive', (data: ArrayBuffer) => {
        if (settled || cancelToken.cancelled || fatalError !== null) {
          return;
        }
        const text = decoder.decodeToString(new Uint8Array(data), { stream: true });
        rawText += text;
        handlePayloads(parser.push(text));
        if (fatalError !== null) {
          settle(null, fatalError);
        }
      });

      httpRequest.on('dataEnd', () => {
        dataEnded = true;
        completeIfReady();
      });

      cancelToken.onCancel(() => {
        settle(null, new CancelledError());
      });

      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false
      };

      httpRequest.requestInStream(url, options).then((code: number) => {
        responseCode = code;
        requestDone = true;
        completeIfReady();
      }).catch((err: Object) => {
        if (settled) {
          return;
        }
        if (cancelToken.cancelled) {
          settle(null, new CancelledError());
          return;
        }
        settle(null, new Error(errorMessage(err)));
      });
    });
  }
}
