import { http } from '@kit.NetworkKit';
import { errorMessage } from '../../common/CancelToken';
import { isHttpUrl } from '../../common/WebUrl';

const CONNECT_TIMEOUT_MS: number = 10000;
const READ_TIMEOUT_MS: number = 10000;
const MAX_RESPONSE_CHARS: number = 1000000;
const DEFAULT_USER_AGENT: string = 'ProunWatch/1.0';

/**
 * 通用 HTTP 请求描述。
 */
export class HttpRequestSpec {
  url: string;
  method: string;
  headers: Record<string, string>;
  body: string;

  constructor(url: string, method: string = 'GET', headers: Record<string, string> = {},
    body: string = '') {
    this.url = url;
    this.method = method;
    this.headers = headers;
    this.body = body;
  }
}

/**
 * HTTP 响应结果。
 */
export class HttpResult {
  status: number;
  body: string;

  constructor(status: number, body: string) {
    this.status = status;
    this.body = body;
  }
}

/**
 * HTTP 传输接口，便于单测注入假实现。
 */
export interface HttpFetcher {
  request(spec: HttpRequestSpec): Promise<HttpResult>;
}

/**
 * 基于鸿蒙 NetworkKit 的受控 HTTP 客户端：限制超时、响应大小与地址安全。
 */
export class HarmonyHttpFetcher implements HttpFetcher {
  async request(spec: HttpRequestSpec): Promise<HttpResult> {
    if (!isHttpUrl(spec.url)) {
      throw new Error('网址不合法或不允许访问');
    }
    const httpRequest = http.createHttp();
    try {
      const header: Record<string, string> = {};
      header['User-Agent'] = DEFAULT_USER_AGENT;
      header['Accept'] = 'application/rss+xml, application/atom+xml, application/json, text/xml, ' +
        'text/html;q=0.8, */*;q=0.5';
      const keys = Object.keys(spec.headers);
      for (let i = 0; i < keys.length; i++) {
        header[keys[i]] = spec.headers[keys[i]];
      }
      const options: http.HttpRequestOptions = {
        method: spec.method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET,
        header: header,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false
      };
      if (spec.body.length > 0) {
        options.extraData = spec.body;
      }
      const response = await httpRequest.request(spec.url, options);
      const status = Number(response.responseCode);
      const body = typeof response.result === 'string' ? response.result : '';
      if (body.length > MAX_RESPONSE_CHARS) {
        throw new Error('响应内容过大，已拒绝处理');
      }
      if (status < 200 || status >= 300) {
        throw new Error(`HTTP ${status}: 请求失败`);
      }
      return new HttpResult(status, body);
    } catch (err) {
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
}
