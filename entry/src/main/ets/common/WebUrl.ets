const TRACKING_KEYS: string[] = ['utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content',
  'fbclid', 'gclid', 'spm'];

/**
 * 校验 URL 是否为外网可访问的 http/https 地址，拒绝本地与私有网段。
 * @param raw 原始地址。
 * @returns 合法返回 true。
 */
export function isHttpUrl(raw: string): boolean {
  const url = raw.trim();
  if (url.length === 0 || url.length > 2048) {
    return false;
  }
  let rest = '';
  const lower = url.toLowerCase();
  if (lower.startsWith('https://')) {
    rest = url.substring(8);
  } else if (lower.startsWith('http://')) {
    rest = url.substring(7);
  } else {
    return false;
  }
  if (rest.length === 0 || rest.startsWith('/') || rest.includes('@')) {
    return false;
  }
  let hostPort = rest;
  const boundary = rest.search(/[/?#]/);
  if (boundary >= 0) {
    hostPort = rest.substring(0, boundary);
  }
  if (hostPort.length === 0 || hostPort.startsWith('[')) {
    return false;
  }
  let host = hostPort;
  const colon = hostPort.indexOf(':');
  if (colon >= 0) {
    const portText = hostPort.substring(colon + 1);
    if (portText.length === 0 || !/^\d{1,5}$/.test(portText)) {
      return false;
    }
    const port = Number(portText);
    if (port < 1 || port > 65535) {
      return false;
    }
    host = hostPort.substring(0, colon);
  }
  host = host.toLowerCase();
  if (host.length === 0 || host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local')) {
    return false;
  }
  if (!/^[a-z0-9.-]+$/.test(host)) {
    return false;
  }
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(host)) {
    const parts = host.split('.');
    for (let i = 0; i < parts.length; i++) {
      if (Number(parts[i]) > 255) {
        return false;
      }
    }
    const first = Number(parts[0]);
    const second = Number(parts[1]);
    if (first === 0 || first === 10 || first === 127) {
      return false;
    }
    if (first === 192 && second === 168) {
      return false;
    }
    if (first === 172 && second >= 16 && second <= 31) {
      return false;
    }
    if (first === 169 && second === 254) {
      return false;
    }
    if (first === 100 && second >= 64 && second <= 127) {
      return false;
    }
    return true;
  }
  if (!host.includes('.')) {
    return false;
  }
  return true;
}

/**
 * 过滤追踪参数。
 * @param query 查询字符串（不含 ?）。
 * @returns 清理后的查询字符串。
 */
function cleanQuery(query: string): string {
  if (query.length === 0) {
    return '';
  }
  const parts = query.split('&');
  const kept: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part.length === 0) {
      continue;
    }
    const eq = part.indexOf('=');
    const key = (eq >= 0 ? part.substring(0, eq) : part).toLowerCase();
    let skip = false;
    for (let j = 0; j < TRACKING_KEYS.length; j++) {
      if (key === TRACKING_KEYS[j]) {
        skip = true;
        break;
      }
    }
    if (!skip) {
      kept.push(part);
    }
  }
  return kept.join('&');
}

/**
 * 规范化 URL 作为去重比较基准。
 * @param raw 原始 URL。
 * @returns 规范化 URL；非法地址返回去空白后的原文。
 */
export function normalizeUrl(raw: string): string {
  const trimmed = raw.trim();
  if (!isHttpUrl(trimmed)) {
    return trimmed;
  }
  const lower = trimmed.toLowerCase();
  const https = lower.startsWith('https://');
  const scheme = https ? 'https://' : 'http://';
  let rest = trimmed.substring(scheme.length);
  const hashIndex = rest.indexOf('#');
  if (hashIndex >= 0) {
    rest = rest.substring(0, hashIndex);
  }
  let query = '';
  const queryIndex = rest.indexOf('?');
  if (queryIndex >= 0) {
    query = cleanQuery(rest.substring(queryIndex + 1));
    rest = rest.substring(0, queryIndex);
  }
  const slashIndex = rest.indexOf('/');
  let hostPort = rest;
  let path = '';
  if (slashIndex >= 0) {
    hostPort = rest.substring(0, slashIndex);
    path = rest.substring(slashIndex);
  }
  hostPort = hostPort.toLowerCase();
  if (hostPort.endsWith(':80') && !https) {
    hostPort = hostPort.substring(0, hostPort.length - 3);
  }
  if (hostPort.endsWith(':443') && https) {
    hostPort = hostPort.substring(0, hostPort.length - 4);
  }
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path === '/') {
    path = '';
  }
  return `${scheme}${hostPort}${path}${query.length > 0 ? `?${query}` : ''}`;
}

/**
 * 生成稳定短哈希（两组 32 位混合，十六进制）。
 * @param text 输入文本。
 * @returns 十六进制哈希字符串。
 */
export function stableHash(text: string): string {
  let h1 = 0x811c9dc5;
  let h2 = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    h1 = Math.imul(h1 ^ code, 0x01000193);
    h2 = Math.imul(h2 + code, 0x85ebca6b);
    h2 = (h2 << 13) | (h2 >>> 19);
  }
  const part1 = (h1 >>> 0).toString(16).padStart(8, '0');
  const part2 = (h2 >>> 0).toString(16).padStart(8, '0');
  return `${part1}${part2}`;
}

/**
 * 计算条目的去重键。
 * @param title 标题。
 * @param url 链接。
 * @param publishedAt 发布时间戳（缺失为 0）。
 * @returns 稳定去重键。
 */
export function itemKeyFor(title: string, url: string, publishedAt: number): string {
  if (url.length > 0 && isHttpUrl(url)) {
    return stableHash(normalizeUrl(url));
  }
  return stableHash(`${title.trim().toLowerCase()}|${publishedAt}`);
}
