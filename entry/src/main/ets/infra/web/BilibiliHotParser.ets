import { asRecord, parseJsonObject, readArray, readNumber, readRecord, readString } from '../../common/JsonUtil';
import { itemKeyFor } from '../../common/WebUrl';
import { WatchItem } from '../../domain/watch/WatchModels';

export const BILIBILI_POPULAR_API: string = 'https://api.bilibili.com/x/web-interface/popular?ps=20&pn=1';
const TITLE_MAX_CHARS: number = 80;

/**
 * 从 URL 中提取主机名与路径查询部分。
 * @param rawUrl 原始 URL。
 * @returns [host, pathAndQuery]。
 */
function extractHostAndPath(rawUrl: string): string[] {
  const lower = rawUrl.trim().toLowerCase();
  const schemeIndex = lower.indexOf('://');
  if (schemeIndex < 0) {
    return ['', ''];
  }
  const rest = lower.substring(schemeIndex + 3);
  let boundary = rest.length;
  const separators: string[] = ['/', '?', '#'];
  for (let i = 0; i < separators.length; i++) {
    const index = rest.indexOf(separators[i]);
    if (index >= 0 && index < boundary) {
      boundary = index;
    }
  }
  const hostPort = rest.substring(0, boundary);
  const colon = hostPort.indexOf(':');
  const host = colon >= 0 ? hostPort.substring(0, colon) : hostPort;
  return [host, rest.substring(boundary)];
}

/**
 * 提取 URL 路径部分，去掉查询串与锚点。
 * @param pathAndQuery 路径与查询串。
 * @returns 路径。
 */
function extractPath(pathAndQuery: string): string {
  let end = pathAndQuery.length;
  const query = pathAndQuery.indexOf('?');
  if (query >= 0 && query < end) {
    end = query;
  }
  const hash = pathAndQuery.indexOf('#');
  if (hash >= 0 && hash < end) {
    end = hash;
  }
  return pathAndQuery.substring(0, end);
}

/**
 * 判断链接是否指向哔哩哔哩热门页面或接口，并返回应抓取的 API 地址。
 * @param rawUrl 原始 URL。
 * @returns 热门接口地址；非热门链接返回 null。
 */
export function bilibiliHotApiUrl(rawUrl: string): string | null {
  const trimmed = rawUrl.trim();
  const parts = extractHostAndPath(trimmed);
  const host = parts[0];
  const path = extractPath(parts[1]);
  if (host === 'api.bilibili.com') {
    if (path === '/x/web-interface/popular' || path === '/x/web-interface/ranking' ||
      path === '/x/web-interface/ranking/v2') {
      return trimmed;
    }
    return null;
  }
  if (host === 'www.bilibili.com' || host === 'bilibili.com' || host === 'm.bilibili.com') {
    if (path.length === 0 || path === '/' || path.includes('/popular') || path.includes('/ranking') ||
      path.includes('/rank') || path.includes('/hot')) {
      return BILIBILI_POPULAR_API;
    }
  }
  return null;
}

/**
 * 判断用户查询是否在请求哔哩哔哩热门内容。
 * @param query 查询文本。
 * @returns 命中返回 true。
 */
export function isBilibiliHotQuery(query: string): boolean {
  const lower = query.toLowerCase();
  const hasBrand = lower.includes('哔哩哔哩') || lower.includes('bilibili') || lower.includes('b站');
  const hasHot = lower.includes('热点') || lower.includes('热门') || lower.includes('热搜') ||
    lower.includes('排行') || lower.includes('榜单') || lower.includes('热榜');
  return hasBrand && hasHot;
}

/**
 * 解析哔哩哔哩热门接口返回的视频条目。
 * @param body 接口 JSON 文本。
 * @param limit 最多返回条数。
 * @returns 热门视频条目。
 */
export function parseBilibiliPopularItems(body: string, limit: number): WatchItem[] {
  if (limit <= 0) {
    return [];
  }
  const payload = parseJsonObject(body);
  const code = readNumber(payload, 'code', 0);
  if (code !== 0) {
    const message = readString(payload, 'message', '未知错误');
    throw new Error(`哔哩哔哩热门接口返回错误：${message}`);
  }
  const data = readRecord(payload, 'data');
  const list = readArray(data, 'list');
  const items: WatchItem[] = [];
  for (let i = 0; i < list.length && items.length < limit; i++) {
    const record = asRecord(list[i]);
    if (record === null) {
      continue;
    }
    const title = readString(record, 'title').trim();
    if (title.length === 0) {
      continue;
    }
    const bvid = readString(record, 'bvid').trim();
    const aid = readNumber(record, 'aid', 0);
    let videoUrl = '';
    if (bvid.length > 0) {
      videoUrl = `https://www.bilibili.com/video/${bvid}`;
    } else if (aid > 0) {
      videoUrl = `https://www.bilibili.com/video/av${aid}`;
    }
    const ownerName = readString(readRecord(record, 'owner'), 'name').trim();
    const view = readNumber(readRecord(record, 'stat'), 'view', 0);
    const parts: string[] = [];
    if (ownerName.length > 0) {
      parts.push(`UP主：${ownerName}`);
    }
    if (view > 0) {
      parts.push(`播放：${view}`);
    }
    const pubdate = readNumber(record, 'pubdate', 0);
    const publishedAt = pubdate > 0 ? pubdate * 1000 : 0;
    items.push(new WatchItem(itemKeyFor(title, videoUrl, publishedAt), title, videoUrl, '哔哩哔哩',
      publishedAt, parts.join(' | ')));
  }
  return items;
}

/**
 * 将热门接口 JSON 格式化为适合模型阅读的文本列表。
 * @param body 接口 JSON 文本。
 * @param maxChars 最大文本长度，<=0 不截断。
 * @returns 格式化文本。
 */
export function formatBilibiliHotText(body: string, maxChars: number): string {
  const items = parseBilibiliPopularItems(body, 20);
  if (items.length === 0) {
    return '哔哩哔哩当前没有热门内容。';
  }
  let output = `哔哩哔哩热门（共 ${items.length} 条）：\n`;
  let included = 0;
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const title = item.title.length > TITLE_MAX_CHARS ? `${item.title.substring(0, TITLE_MAX_CHARS)}…` : item.title;
    let entry = `${i + 1}. ${title}\n`;
    if (item.snippet.length > 0) {
      entry += `   ${item.snippet}\n`;
    }
    if (item.url.length > 0) {
      entry += `   链接：${item.url}\n`;
    }
    if (maxChars > 0 && output.length + entry.length > maxChars) {
      if (included === 0) {
        const remaining = maxChars - output.length - 1;
        if (remaining > 0) {
          output += entry.substring(0, remaining);
        }
      }
      output += '…（列表已截断）';
      break;
    }
    output += entry;
    included++;
  }
  return output;
}
