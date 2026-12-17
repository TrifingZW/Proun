import { asRecord, parseJsonObject, readString, readStringArray } from '../../common/JsonUtil';

/**
 * 每日关注配置。
 */
export class WatchSpec {
  topic: string;
  feeds: string[];
  searchQuery: string;

  constructor(topic: string, feeds: string[] = [], searchQuery: string = '') {
    this.topic = topic;
    this.feeds = feeds;
    this.searchQuery = searchQuery;
  }

  /**
   * 序列化为 JSON 文本。
   * @returns JSON 文本。
   */
  toJson(): string {
    return JSON.stringify(this);
  }
}

/**
 * 统一后的抓取条目。
 */
export class WatchItem {
  key: string;
  title: string;
  url: string;
  source: string;
  publishedAt: number;
  snippet: string;

  constructor(key: string, title: string, url: string, source: string, publishedAt: number,
    snippet: string) {
    this.key = key;
    this.title = title;
    this.url = url;
    this.source = source;
    this.publishedAt = publishedAt;
    this.snippet = snippet;
  }
}

/**
 * Feed 解析结果。
 */
export class ParsedFeed {
  title: string;
  items: WatchItem[];

  constructor(title: string = '', items: WatchItem[] = []) {
    this.title = title;
    this.items = items;
  }
}

/**
 * 解析关注配置 JSON。
 * @param text JSON 文本。
 * @returns 配置对象，解析失败返回 null。
 */
export function parseWatchSpec(text: string): WatchSpec | null {
  if (text.length === 0) {
    return null;
  }
  try {
    const record = asRecord(parseJsonObject(text));
    if (record === null) {
      return null;
    }
    const topic = readString(record, 'topic').trim();
    const feeds = readStringArray(record, 'feeds');
    const searchQuery = readString(record, 'searchQuery').trim();
    if (topic.length === 0) {
      return null;
    }
    return new WatchSpec(topic, feeds, searchQuery);
  } catch (err) {
    return null;
  }
}
