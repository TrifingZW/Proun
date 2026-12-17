import { asRecord, parseJsonObject, readArray, readString } from '../../common/JsonUtil';
import { isHttpUrl, itemKeyFor } from '../../common/WebUrl';
import { ParsedFeed, WatchItem } from '../../domain/watch/WatchModels';
import { htmlToText } from './HtmlTextExtractor';

const FEED_MAX_ITEMS: number = 60;
const SNIPPET_MAX_CHARS: number = 400;
const TITLE_MAX_CHARS: number = 300;

/**
 * 移除 CDATA 包裹并去空白。
 * @param raw 原始字段内容。
 * @returns 去包裹文本。
 */
function unwrapCdata(raw: string): string {
  let text = raw.trim();
  if (text.startsWith('<![CDATA[') && text.endsWith(']]>')) {
    text = text.substring(9, text.length - 3);
  }
  return text.trim();
}

/**
 * 提取标签内容。
 * @param block 片段文本。
 * @param tags 候选标签名（按优先级）。
 * @returns 原始标签内容，未找到返回空字符串。
 */
function extractTag(block: string, tags: string[]): string {
  for (let i = 0; i < tags.length; i++) {
    const tag = tags[i];
    const pattern = new RegExp(`<${tag}(?:\\s[^>]*)?>([\\s\\S]*?)</${tag}>`, 'i');
    const match = pattern.exec(block);
    if (match !== null) {
      const value = match[1];
      if (typeof value === 'string') {
        return value;
      }
    }
  }
  return '';
}

/**
 * 读取标签属性值。
 * @param tagText 标签文本。
 * @param name 属性名。
 * @returns 属性值，未找到返回空字符串。
 */
function readAttr(tagText: string, name: string): string {
  const pattern = new RegExp(`${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`, 'i');
  const match = pattern.exec(tagText);
  if (match === null) {
    return '';
  }
  const first = match[1];
  if (typeof first === 'string' && first.length > 0) {
    return first;
  }
  const second = match[2];
  if (typeof second === 'string') {
    return second;
  }
  return '';
}

/**
 * 从 Atom 条目中提取链接。
 * @param block 条目片段。
 * @returns 链接文本。
 */
function extractAtomLink(block: string): string {
  const linkPattern = /<link\b[^>]*>/gi;
  let match = linkPattern.exec(block);
  let fallback = '';
  while (match !== null) {
    const tagText = match[0];
    const href = readAttr(tagText, 'href').trim();
    const rel = readAttr(tagText, 'rel').trim().toLowerCase();
    if (href.length > 0) {
      if (rel.length === 0 || rel === 'alternate') {
        return href;
      }
      if (fallback.length === 0) {
        fallback = href;
      }
    }
    match = linkPattern.exec(block);
  }
  return fallback;
}

/**
 * 解析时间字符串为毫秒时间戳。
 * @param text 时间文本。
 * @returns 时间戳，失败返回 0。
 */
function parseDateMs(text: string): number {
  const trimmed = text.trim();
  if (trimmed.length === 0) {
    return 0;
  }
  const ms = Date.parse(trimmed);
  if (Number.isNaN(ms) || ms <= 0) {
    return 0;
  }
  return ms;
}

/**
 * 解析 RSS 2.0。
 * @param xml XML 文本。
 * @param sourceUrl 来源地址。
 * @returns 解析结果。
 */
function parseRss(xml: string, sourceUrl: string): ParsedFeed {
  let prefix = xml;
  const itemStart = xml.search(/<item\b/i);
  if (itemStart >= 0) {
    prefix = xml.substring(0, itemStart);
  }
  let channelTitle = htmlToText(unwrapCdata(extractTag(prefix, ['title'])), TITLE_MAX_CHARS);
  if (channelTitle.length === 0) {
    channelTitle = sourceUrl;
  }
  const items: WatchItem[] = [];
  const itemPattern = /<item\b[^>]*>([\s\S]*?)<\/item>/gi;
  let match = itemPattern.exec(xml);
  while (match !== null && items.length < FEED_MAX_ITEMS) {
    const rawBlock = match[1];
    if (typeof rawBlock === 'string') {
      const block = rawBlock;
      const title = htmlToText(unwrapCdata(extractTag(block, ['title'])), TITLE_MAX_CHARS);
      let link = unwrapCdata(extractTag(block, ['link'])).trim();
      if (!isHttpUrl(link)) {
        const guid = unwrapCdata(extractTag(block, ['guid'])).trim();
        if (isHttpUrl(guid)) {
          link = guid;
        }
      }
      const descriptionRaw = extractTag(block, ['content:encoded', 'description', 'content', 'summary']);
      const snippet = htmlToText(unwrapCdata(descriptionRaw), SNIPPET_MAX_CHARS);
      const dateRaw = unwrapCdata(extractTag(block, ['pubDate', 'published', 'updated', 'dc:date']));
      const publishedAt = parseDateMs(dateRaw);
      if (title.length > 0 || snippet.length > 0) {
        const url = isHttpUrl(link) ? link : '';
        const key = itemKeyFor(title, url, publishedAt);
        items.push(new WatchItem(key, title.length > 0 ? title : '(无标题)', url, channelTitle, publishedAt,
          snippet));
      }
    }
    match = itemPattern.exec(xml);
  }
  return new ParsedFeed(channelTitle, items);
}

/**
 * 解析 Atom。
 * @param xml XML 文本。
 * @param sourceUrl 来源地址。
 * @returns 解析结果。
 */
function parseAtom(xml: string, sourceUrl: string): ParsedFeed {
  let prefix = xml;
  const entryStart = xml.search(/<entry\b/i);
  if (entryStart >= 0) {
    prefix = xml.substring(0, entryStart);
  }
  let feedTitle = htmlToText(unwrapCdata(extractTag(prefix, ['title'])), TITLE_MAX_CHARS);
  if (feedTitle.length === 0) {
    feedTitle = sourceUrl;
  }
  const items: WatchItem[] = [];
  const entryPattern = /<entry\b[^>]*>([\s\S]*?)<\/entry>/gi;
  let match = entryPattern.exec(xml);
  while (match !== null && items.length < FEED_MAX_ITEMS) {
    const rawBlock = match[1];
    if (typeof rawBlock === 'string') {
      const block = rawBlock;
      const title = htmlToText(unwrapCdata(extractTag(block, ['title'])), TITLE_MAX_CHARS);
      let link = extractAtomLink(block).trim();
      if (!isHttpUrl(link)) {
        const id = unwrapCdata(extractTag(block, ['id'])).trim();
        if (isHttpUrl(id)) {
          link = id;
        }
      }
      const contentRaw = extractTag(block, ['content', 'summary']);
      const snippet = htmlToText(unwrapCdata(contentRaw), SNIPPET_MAX_CHARS);
      const dateRaw = unwrapCdata(extractTag(block, ['published', 'updated']));
      const publishedAt = parseDateMs(dateRaw);
      if (title.length > 0 || snippet.length > 0) {
        const url = isHttpUrl(link) ? link : '';
        const key = itemKeyFor(title, url, publishedAt);
        items.push(new WatchItem(key, title.length > 0 ? title : '(无标题)', url, feedTitle, publishedAt,
          snippet));
      }
    }
    match = entryPattern.exec(xml);
  }
  return new ParsedFeed(feedTitle, items);
}

/**
 * 解析 JSON Feed。
 * @param text JSON 文本。
 * @param sourceUrl 来源地址。
 * @returns 解析结果。
 */
function parseJsonFeed(text: string, sourceUrl: string): ParsedFeed {
  const payload = parseJsonObject(text);
  let feedTitle = readString(payload, 'title').trim();
  if (feedTitle.length === 0) {
    feedTitle = sourceUrl;
  }
  const items: WatchItem[] = [];
  const records = readArray(payload, 'items');
  for (let i = 0; i < records.length && items.length < FEED_MAX_ITEMS; i++) {
    const record = asRecord(records[i]);
    if (record === null) {
      continue;
    }
    const title = htmlToText(readString(record, 'title'), TITLE_MAX_CHARS);
    let url = readString(record, 'url').trim();
    if (!isHttpUrl(url)) {
      const external = readString(record, 'external_url').trim();
      url = isHttpUrl(external) ? external : '';
    }
    const contentHtml = readString(record, 'content_html');
    let contentText = readString(record, 'content_text');
    if (contentText.length === 0) {
      contentText = readString(record, 'summary');
    }
    if (contentText.length === 0) {
      contentText = contentHtml;
    }
    const snippet = htmlToText(contentText, SNIPPET_MAX_CHARS);
    let publishedAt = parseDateMs(readString(record, 'date_published'));
    if (publishedAt === 0) {
      publishedAt = parseDateMs(readString(record, 'date_modified'));
    }
    if (title.length > 0 || snippet.length > 0) {
      const key = itemKeyFor(title, url, publishedAt);
      items.push(new WatchItem(key, title.length > 0 ? title : '(无标题)', url, feedTitle, publishedAt, snippet));
    }
  }
  return new ParsedFeed(feedTitle, items);
}

/**
 * 解析 RSS / Atom / JSON Feed 文本。
 * @param body 响应正文。
 * @param sourceUrl 来源地址。
 * @returns 解析后的 Feed。
 */
export function parseFeed(body: string, sourceUrl: string): ParsedFeed {
  const trimmed = body.trim();
  if (trimmed.length === 0) {
    throw new Error('Feed 内容为空');
  }
  if (trimmed.startsWith('{')) {
    return parseJsonFeed(trimmed, sourceUrl);
  }
  const lower = trimmed.toLowerCase();
  const hasItem = lower.includes('<item');
  const hasEntry = lower.includes('<entry');
  if (hasItem || lower.includes('<rss') || lower.includes('<channel')) {
    const rss = parseRss(trimmed, sourceUrl);
    if (rss.items.length > 0 || !hasEntry) {
      return rss;
    }
  }
  if (hasEntry || lower.includes('<feed')) {
    return parseAtom(trimmed, sourceUrl);
  }
  throw new Error('不支持的 Feed 格式');
}
