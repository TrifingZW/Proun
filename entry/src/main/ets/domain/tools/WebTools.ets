import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { formatDateTime } from '../../common/TimeFormat';
import { isHttpUrl } from '../../common/WebUrl';
import { ToolResult } from '../models/ToolDefinition';
import { ParsedFeed, WatchItem } from '../watch/WatchModels';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

const WEB_OUTPUT_MAX: number = 4000;

function truncateWebText(text: string, maxLength: number): string {
  const trimmed = text.trim();
  return trimmed.length > maxLength ? `${trimmed.substring(0, maxLength)}…` : trimmed;
}

/**
 * 使用已配置搜索服务搜索网页/新闻。
 */
export class WebSearchTool implements AgentTool {
  readonly name: string = 'web_search';
  readonly description: string = '搜索网页或新闻并返回标题、链接与摘要。已配置 Tavily/Brave 时优先使用，未配置或失败时自动使用内置新闻搜索与 Bing 搜索。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('web', 'web', true, false,
    ['搜索', '查一下', '搜一下', '网上', '新闻', '最新消息', '热点', '热搜', 'AI 新闻', 'search', 'web', '冲浪']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['query'] = propSchema('string', '搜索关键词或问题，最多 200 字符。');
    props['limit'] = propSchema('integer', '可选，返回条数，1 到 10，默认 5。');
    this.parameters = objectSchema(props, ['query']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = context.search;
    if (gateway === undefined) {
      return ToolResult.failure('搜索能力不可用');
    }
    const query = readString(args, 'query', '').trim();
    if (query.length === 0) {
      return ToolResult.failure('缺少搜索关键词');
    }
    if (query.length > 200) {
      return ToolResult.failure('搜索关键词过长，最多 200 字符');
    }
    let limit = 5;
    const limitValue = readField(args, 'limit');
    if (limitValue !== null) {
      if (typeof limitValue !== 'number' || !Number.isInteger(limitValue) || limitValue < 1 || limitValue > 10) {
        return ToolResult.failure('limit 必须是 1 到 10 的整数');
      }
      limit = limitValue;
    }
    try {
      const configured = await gateway.isConfigured();
      if (!configured) {
        return ToolResult.failure('尚未配置搜索服务，请让用户在设置中配置 Tavily 或 Brave 的 API Key');
      }
      const items: WatchItem[] = await gateway.search(query, limit);
      if (items.length === 0) {
        return ToolResult.success(`没有找到与“${query}”相关的结果。`);
      }
      let output = `搜索结果（${items.length} 条）：\n`;
      for (let i = 0; i < items.length; i++) {
        const item = items[i];
        const published = item.publishedAt > 0 ? formatDateTime(item.publishedAt) : '时间未知';
        const entry = `${i + 1}. ${item.title}\n` +
          `   来源：${item.source} | 时间：${published}\n` +
          (item.url.length > 0 ? `   链接：${item.url}\n` : '') +
          (item.snippet.length > 0 ? `   摘要：${truncateWebText(item.snippet, 300)}\n` : '');
        if (output.length + entry.length > WEB_OUTPUT_MAX) {
          output += '…（结果已截断）';
          break;
        }
        output += entry;
      }
      return ToolResult.success(output);
    } catch (err) {
      return ToolResult.failure(`搜索失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 抓取网页并提取纯文本。
 */
export class WebFetchTool implements AgentTool {
  readonly name: string = 'web_fetch';
  readonly description: string = '抓取一个 http/https 网页并提取纯文本内容（不支持 JS 渲染页面），文本最多返回 4000 字符；哔哩哔哩热门页面和热门接口会自动解析为热门视频列表。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('web', 'web', true, false,
    ['网页内容', '读取网页', '打开网页内容', '抓取网页', '网站内容', '拉取', '抓取', '热点', '热门', '网页',
      '页面', '链接', '哔哩哔哩', 'bilibili', 'B站', 'fetch page']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['url'] = propSchema('string', '要抓取的 http 或 https 网页地址。');
    this.parameters = objectSchema(props, ['url']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = context.feeds;
    if (gateway === undefined) {
      return ToolResult.failure('网页抓取能力不可用');
    }
    const url = readString(args, 'url', '').trim();
    if (!isHttpUrl(url)) {
      return ToolResult.failure('请提供合法的 http 或 https 网页地址');
    }
    try {
      const text = await gateway.fetchPageText(url, WEB_OUTPUT_MAX);
      if (text.trim().length === 0) {
        return ToolResult.success('网页没有可提取的文本内容。');
      }
      return ToolResult.success(`网页内容（${url}）：\n${truncateWebText(text, WEB_OUTPUT_MAX)}`);
    } catch (err) {
      return ToolResult.failure(`抓取网页失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 抓取 RSS / Atom / JSON Feed 并列出最新条目。
 */
export class FetchFeedTool implements AgentTool {
  readonly name: string = 'fetch_feed';
  readonly description: string = '抓取 RSS、Atom 或 JSON Feed，并列出最新条目的标题、时间、链接与摘要。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('web', 'web', true, false,
    ['rss', 'feed', '订阅', '订阅源', '博客更新', '最新文章']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['url'] = propSchema('string', 'Feed 地址（RSS / Atom / JSON Feed）。');
    this.parameters = objectSchema(props, ['url']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = context.feeds;
    if (gateway === undefined) {
      return ToolResult.failure('Feed 抓取能力不可用');
    }
    const url = readString(args, 'url', '').trim();
    if (!isHttpUrl(url)) {
      return ToolResult.failure('请提供合法的 http 或 https Feed 地址');
    }
    try {
      const feed: ParsedFeed = await gateway.fetchFeed(url);
      if (feed.items.length === 0) {
        return ToolResult.success(`订阅源“${feed.title}”当前没有条目。`);
      }
      let output = `订阅源：${feed.title}（${feed.items.length} 条）\n`;
      const count = feed.items.length > 15 ? 15 : feed.items.length;
      for (let i = 0; i < count; i++) {
        const item = feed.items[i];
        const published = item.publishedAt > 0 ? formatDateTime(item.publishedAt) : '时间未知';
        const entry = `${i + 1}. ${item.title}\n` +
          `   时间：${published}\n` +
          (item.url.length > 0 ? `   链接：${item.url}\n` : '') +
          (item.snippet.length > 0 ? `   摘要：${truncateWebText(item.snippet, 200)}\n` : '');
        if (output.length + entry.length > WEB_OUTPUT_MAX) {
          output += '…（条目已截断）';
          break;
        }
        output += entry;
      }
      return ToolResult.success(output);
    } catch (err) {
      return ToolResult.failure(`抓取 Feed 失败：${errorMessage(err as Object)}`);
    }
  }
}
