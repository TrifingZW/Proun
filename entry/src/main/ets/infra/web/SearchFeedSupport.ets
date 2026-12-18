import { WatchItem } from '../../domain/watch/WatchModels';
import { parseFeed } from './FeedParser';

export const GOOGLE_NEWS_SEARCH_ENDPOINT: string = 'https://news.google.com/rss/search';
export const BING_SEARCH_ENDPOINT: string = 'https://cn.bing.com/search';
export const QBIT_AI_FEED_URL: string = 'https://www.qbitai.com/feed';

/**
 * 将搜索条数限制在 1 到 20 之间。
 * @param limit 原始条数。
 * @returns 有效条数。
 */
export function normalizeSearchLimit(limit: number): number {
  const bounded = Math.floor(limit);
  if (!Number.isFinite(bounded) || bounded < 1) {
    return 1;
  }
  return bounded > 20 ? 20 : bounded;
}

/**
 * 构造 Google News RSS 搜索地址。
 * @param query 搜索关键词。
 * @param limit 条数，仅用于接口调用方一致性。
 * @returns 搜索地址。
 */
export function buildGoogleNewsSearchUrl(query: string, limit: number): string {
  const count = normalizeSearchLimit(limit);
  return `${GOOGLE_NEWS_SEARCH_ENDPOINT}?q=${encodeURIComponent(query)}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans` +
    `&num=${count}`;
}

/**
 * 构造 Bing RSS 搜索地址。
 * @param query 搜索关键词。
 * @param limit 条数。
 * @returns 搜索地址。
 */
export function buildBingSearchUrl(query: string, limit: number): string {
  const count = normalizeSearchLimit(limit);
  return `${BING_SEARCH_ENDPOINT}?q=${encodeURIComponent(query)}&format=rss&count=${count}`;
}

/**
 * 解析 RSS 搜索结果并统一为关注条目。
 * @param body RSS 响应文本。
 * @param sourceUrl 来源地址。
 * @param sourceName 来源展示名。
 * @param limit 最多返回条数。
 * @returns 搜索结果条目。
 */
export function parseSearchFeed(body: string, sourceUrl: string, sourceName: string,
  limit: number): WatchItem[] {
  const bounded = normalizeSearchLimit(limit);
  const feed = parseFeed(body, sourceUrl);
  const items: WatchItem[] = [];
  for (let i = 0; i < feed.items.length && items.length < bounded; i++) {
    const item = feed.items[i];
    if (item.title.length === 0 && item.url.length === 0) {
      continue;
    }
    items.push(new WatchItem(item.key, item.title, item.url, sourceName, item.publishedAt, item.snippet));
  }
  return items;
}

/**
 * 判断字符是否为 ASCII 字母或数字。
 * @param ch 单个字符。
 * @returns 是字母或数字返回 true。
 */
function isAsciiWordChar(ch: string): boolean {
  if (ch.length === 0) {
    return false;
  }
  return (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9');
}

/**
 * 判断文本中是否出现独立的 ASCII 关键词。
 * @param text 小写文本。
 * @param word 小写关键词。
 * @returns 命中返回 true。
 */
function containsAsciiWord(text: string, word: string): boolean {
  let from = 0;
  while (true) {
    const index = text.indexOf(word, from);
    if (index < 0) {
      return false;
    }
    const before = index > 0 ? text.charAt(index - 1) : '';
    const afterIndex = index + word.length;
    const after = afterIndex < text.length ? text.charAt(afterIndex) : '';
    if (!isAsciiWordChar(before) && !isAsciiWordChar(after)) {
      return true;
    }
    from = index + 1;
  }
}

/**
 * 判断查询是否属于 AI 行业新闻检索，用于补充可靠的 AI 新闻源。
 * @param query 查询文本。
 * @returns 命中返回 true。
 */
export function isAiNewsQuery(query: string): boolean {
  const lower = query.toLowerCase();
  const chineseTerms: string[] = ['人工智能', '大模型', '机器学习', '深度学习', '智能体', '生成式', '算力', '多模态'];
  for (let i = 0; i < chineseTerms.length; i++) {
    if (lower.includes(chineseTerms[i])) {
      return true;
    }
  }
  const asciiTerms: string[] = ['ai', 'llm', 'aigc', 'openai', 'chatgpt', 'deepseek', 'claude', 'gemini', 'gpt'];
  for (let i = 0; i < asciiTerms.length; i++) {
    if (containsAsciiWord(lower, asciiTerms[i])) {
      return true;
    }
  }
  return false;
}
