import { asRecord, parseJsonObject, readArray, readString } from '../../common/JsonUtil';
import { itemKeyFor } from '../../common/WebUrl';
import { WatchItem } from '../../domain/watch/WatchModels';
import { SearchGateway } from '../../domain/watch/WatchPorts';
import { htmlToText } from './HtmlTextExtractor';
import { HttpFetcher, HttpRequestSpec } from './HttpFetcher';
import { SearchConfigStore, SEARCH_PROVIDER_BRAVE, SEARCH_PROVIDER_TAVILY } from './SearchConfigStore';

const TAVILY_ENDPOINT: string = 'https://api.tavily.com/search';
const BRAVE_ENDPOINT: string = 'https://api.search.brave.com/res/v1/news/search';
const SNIPPET_MAX_CHARS: number = 400;
const SEARCH_MAX_LIMIT: number = 20;

/**
 * 搜索服务实现：支持 Tavily 与 Brave News，使用已保存的提供者与密钥配置。
 */
export class HarmonySearchGateway implements SearchGateway {
  private fetcher: HttpFetcher;
  private config: SearchConfigStore;

  constructor(fetcher: HttpFetcher, config: SearchConfigStore) {
    this.fetcher = fetcher;
    this.config = config;
  }

  async isConfigured(): Promise<boolean> {
    return this.config.isConfigured();
  }

  async search(query: string, limit: number): Promise<WatchItem[]> {
    const provider = await this.config.getProvider();
    const apiKey = await this.config.getApiKey();
    if (provider.length === 0 || apiKey.length === 0) {
      throw new Error('尚未配置搜索服务，请先在设置中配置搜索源或为关注任务提供 Feed 地址');
    }
    return this.perform(provider, apiKey, query, limit);
  }

  async testConnection(provider: string, apiKey: string): Promise<string> {
    const normalizedProvider = provider.trim();
    if (normalizedProvider !== SEARCH_PROVIDER_TAVILY && normalizedProvider !== SEARCH_PROVIDER_BRAVE) {
      throw new Error('请选择搜索服务提供者');
    }
    let key = apiKey.trim();
    if (key.length === 0) {
      const savedProvider = await this.config.getProvider();
      if (savedProvider === normalizedProvider) {
        key = await this.config.getApiKey();
      }
    }
    if (key.length === 0) {
      throw new Error('请输入搜索 API Key');
    }
    const items = await this.perform(normalizedProvider, key, 'AI 新闻', 3);
    return `搜索服务连接成功，返回 ${items.length} 条结果。`;
  }

  /**
   * 按提供者执行搜索请求。
   * @param provider 提供者。
   * @param apiKey 密钥。
   * @param query 查询。
   * @param limit 条数。
   * @returns 统一条目。
   */
  private async perform(provider: string, apiKey: string, query: string, limit: number): Promise<WatchItem[]> {
    let boundedLimit = limit;
    if (boundedLimit < 1) {
      boundedLimit = 1;
    }
    if (boundedLimit > SEARCH_MAX_LIMIT) {
      boundedLimit = SEARCH_MAX_LIMIT;
    }
    if (provider === SEARCH_PROVIDER_TAVILY) {
      return this.searchTavily(apiKey, query, boundedLimit);
    }
    if (provider === SEARCH_PROVIDER_BRAVE) {
      return this.searchBrave(apiKey, query, boundedLimit);
    }
    throw new Error('不支持的搜索服务');
  }

  /**
   * 解析搜索时间字段。
   * @param text 时间文本。
   * @returns 时间戳，失败返回 0。
   */
  private parseDate(text: string): number {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return 0;
    }
    const ms = Date.parse(trimmed);
    return Number.isNaN(ms) || ms <= 0 ? 0 : ms;
  }

  /**
   * Tavily 搜索。
   * @param apiKey API Key。
   * @param query 查询。
   * @param limit 条数。
   * @returns 统一条目。
   */
  private async searchTavily(apiKey: string, query: string, limit: number): Promise<WatchItem[]> {
    const payload: Record<string, Object> = {};
    payload['query'] = query;
    payload['max_results'] = limit;
    payload['topic'] = 'news';
    payload['search_depth'] = 'basic';
    const headers: Record<string, string> = {};
    headers['Content-Type'] = 'application/json';
    headers['Authorization'] = `Bearer ${apiKey}`;
    const response = await this.fetcher.request(
      new HttpRequestSpec(TAVILY_ENDPOINT, 'POST', headers, JSON.stringify(payload))
    );
    const data = parseJsonObject(response.body);
    const results = readArray(data, 'results');
    const items: WatchItem[] = [];
    for (let i = 0; i < results.length; i++) {
      const record = asRecord(results[i]);
      if (record === null) {
        continue;
      }
      const title = htmlToText(readString(record, 'title'), 300);
      const url = readString(record, 'url').trim();
      const snippet = htmlToText(readString(record, 'content'), SNIPPET_MAX_CHARS);
      const publishedAt = this.parseDate(readString(record, 'published_date'));
      if (title.length === 0 && url.length === 0) {
        continue;
      }
      const key = itemKeyFor(title, url, publishedAt);
      items.push(new WatchItem(key, title.length > 0 ? title : '(无标题)', url, 'Tavily', publishedAt, snippet));
    }
    return items;
  }

  /**
   * Brave News 搜索。
   * @param apiKey API Key。
   * @param query 查询。
   * @param limit 条数。
   * @returns 统一条目。
   */
  private async searchBrave(apiKey: string, query: string, limit: number): Promise<WatchItem[]> {
    const url = `${BRAVE_ENDPOINT}?q=${encodeURIComponent(query)}&count=${limit}&freshness=pd`;
    const headers: Record<string, string> = {};
    headers['Accept'] = 'application/json';
    headers['X-Subscription-Token'] = apiKey;
    const response = await this.fetcher.request(new HttpRequestSpec(url, 'GET', headers));
    const data = parseJsonObject(response.body);
    const results = readArray(data, 'results');
    const items: WatchItem[] = [];
    for (let i = 0; i < results.length; i++) {
      const record = asRecord(results[i]);
      if (record === null) {
        continue;
      }
      const title = htmlToText(readString(record, 'title'), 300);
      const itemUrl = readString(record, 'url').trim();
      const snippet = htmlToText(readString(record, 'description'), SNIPPET_MAX_CHARS);
      const publishedAt = this.parseDate(readString(record, 'page_age'));
      if (title.length === 0 && itemUrl.length === 0) {
        continue;
      }
      const key = itemKeyFor(title, itemUrl, publishedAt);
      items.push(new WatchItem(key, title.length > 0 ? title : '(无标题)', itemUrl, 'Brave', publishedAt,
        snippet));
    }
    return items;
  }
}
