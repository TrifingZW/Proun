import { isHttpUrl } from '../../common/WebUrl';
import { ParsedFeed } from '../../domain/watch/WatchModels';
import { FeedGateway } from '../../domain/watch/WatchPorts';
import { bilibiliHotApiUrl, formatBilibiliHotText } from './BilibiliHotParser';
import { parseFeed } from './FeedParser';
import { htmlToText } from './HtmlTextExtractor';
import { HttpFetcher, HttpRequestSpec } from './HttpFetcher';

const PAGE_TEXT_MAX_CHARS: number = 600;

/**
 * 基于受控 HTTP 客户端的 Feed/网页抓取实现。
 */
export class HarmonyFeedGateway implements FeedGateway {
  private fetcher: HttpFetcher;

  constructor(fetcher: HttpFetcher) {
    this.fetcher = fetcher;
  }

  /**
   * 抓取并解析 Feed。
   * @param url Feed 地址。
   * @returns 解析结果。
   */
  async fetchFeed(url: string): Promise<ParsedFeed> {
    if (!isHttpUrl(url)) {
      throw new Error('Feed 地址不合法');
    }
    const response = await this.fetcher.request(new HttpRequestSpec(url, 'GET'));
    return parseFeed(response.body, url);
  }

  /**
   * 抓取网页并提取纯文本。
   * @param url 页面地址。
   * @param maxChars 返回文本最大字符数。
   * @returns 纯文本。
   */
  async fetchPageText(url: string, maxChars: number = PAGE_TEXT_MAX_CHARS): Promise<string> {
    if (!isHttpUrl(url)) {
      throw new Error('网页地址不合法');
    }
    const bilibiliApi = bilibiliHotApiUrl(url);
    if (bilibiliApi !== null) {
      const apiHeaders: Record<string, string> = {};
      apiHeaders['Accept'] = 'application/json, text/plain;q=0.9, */*;q=0.5';
      apiHeaders['Referer'] = 'https://www.bilibili.com/';
      const apiResponse = await this.fetcher.request(new HttpRequestSpec(bilibiliApi, 'GET', apiHeaders));
      return formatBilibiliHotText(apiResponse.body, maxChars);
    }
    const headers: Record<string, string> = {};
    headers['Accept'] = 'text/html, text/plain;q=0.9, */*;q=0.5';
    const response = await this.fetcher.request(new HttpRequestSpec(url, 'GET', headers));
    return htmlToText(response.body, maxChars);
  }
}
