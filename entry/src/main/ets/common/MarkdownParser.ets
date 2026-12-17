export enum MarkdownBlockType {
  HEADING = 'heading',
  PARAGRAPH = 'paragraph',
  CODE = 'code',
  QUOTE = 'quote',
  LIST = 'list',
  TABLE = 'table',
  RULE = 'rule',
  IMAGE = 'image'
}

/**
 * 行内 Markdown 片段样式。
 */
export class MarkdownInline {
  text: string;
  bold: boolean;
  italic: boolean;
  strike: boolean;
  code: boolean;
  linkUrl: string;

  constructor(text: string, bold: boolean = false, italic: boolean = false, strike: boolean = false,
    code: boolean = false, linkUrl: string = '') {
    this.text = text;
    this.bold = bold;
    this.italic = italic;
    this.strike = strike;
    this.code = code;
    this.linkUrl = linkUrl;
  }
}

/**
 * 扁平化后的列表项（depth 表示嵌套层级）。
 */
export class MarkdownListItem {
  ordered: boolean;
  marker: string;
  depth: number;
  checked: number;
  text: string;

  constructor(ordered: boolean, marker: string, depth: number, checked: number, text: string) {
    this.ordered = ordered;
    this.marker = marker;
    this.depth = depth;
    this.checked = checked;
    this.text = text;
  }
}

/**
 * Markdown 块节点。
 */
export class MarkdownBlock {
  type: string;
  level: number = 0;
  text: string = '';
  language: string = '';
  code: string = '';
  items: MarkdownListItem[] = [];
  headers: string[] = [];
  aligns: string[] = [];
  rows: Array<Array<string>> = [];
  nested: MarkdownBlock[] = [];
  url: string = '';

  constructor(type: string) {
    this.type = type;
  }
}

class ListMatch {
  indent: number;
  marker: string;
  ordered: boolean;
  content: string;

  constructor(indent: number, marker: string, ordered: boolean, content: string) {
    this.indent = indent;
    this.marker = marker;
    this.ordered = ordered;
    this.content = content;
  }
}

class LinkMatch {
  label: string;
  url: string;
  end: number;

  constructor(label: string, url: string, end: number) {
    this.label = label;
    this.url = url;
    this.end = end;
  }
}

function isAlphaNumeric(ch: string): boolean {
  if (ch.length === 0) {
    return false;
  }
  const code = ch.charCodeAt(0);
  return (code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
}

function isEscapable(ch: string): boolean {
  return '\\`*_{}[]()#+-.!|>~'.indexOf(ch) >= 0;
}

function appendSegment(out: MarkdownInline[], text: string, bold: boolean, italic: boolean, strike: boolean,
  code: boolean, linkUrl: string): void {
  if (text.length === 0) {
    return;
  }
  if (out.length > 0) {
    const last = out[out.length - 1];
    if (last.bold === bold && last.italic === italic && last.strike === strike && last.code === code &&
      last.linkUrl === linkUrl) {
      last.text += text;
      return;
    }
  }
  out.push(new MarkdownInline(text, bold, italic, strike, code, linkUrl));
}

function findClosingDelimiter(text: string, start: number, delimiter: string): number {
  let pos = start;
  while (pos < text.length) {
    const found = text.indexOf(delimiter, pos);
    if (found < 0) {
      return -1;
    }
    if (found > 0 && text.charAt(found - 1) === '\\') {
      pos = found + delimiter.length;
      continue;
    }
    return found;
  }
  return -1;
}

function parseLinkAt(text: string, start: number, isImage: boolean): LinkMatch | null {
  let index = start + (isImage ? 2 : 1);
  let labelEnd = -1;
  let bracketDepth = 1;
  while (index < text.length) {
    const ch = text.charAt(index);
    if (ch === '\\') {
      index += 2;
      continue;
    }
    if (ch === '[') {
      bracketDepth++;
    } else if (ch === ']') {
      bracketDepth--;
      if (bracketDepth === 0) {
        labelEnd = index;
        break;
      }
    }
    index++;
  }
  if (labelEnd < 0 || labelEnd + 1 >= text.length || text.charAt(labelEnd + 1) !== '(') {
    return null;
  }
  const label = text.substring(start + (isImage ? 2 : 1), labelEnd);
  let pos = labelEnd + 2;
  let parenDepth = 1;
  while (pos < text.length) {
    const ch = text.charAt(pos);
    if (ch === '\\') {
      pos += 2;
      continue;
    }
    if (ch === '(') {
      parenDepth++;
    } else if (ch === ')') {
      parenDepth--;
      if (parenDepth === 0) {
        break;
      }
    }
    pos++;
  }
  if (pos >= text.length) {
    return null;
  }
  let rawTarget = text.substring(labelEnd + 2, pos).trim();
  if (rawTarget.startsWith('<')) {
    const closeAngle = rawTarget.indexOf('>');
    if (closeAngle > 0) {
      rawTarget = rawTarget.substring(1, closeAngle);
    }
  } else {
    const space = rawTarget.indexOf(' ');
    if (space >= 0) {
      rawTarget = rawTarget.substring(0, space);
    }
  }
  return new LinkMatch(label, rawTarget.trim(), pos + 1);
}

function scanInline(text: string, bold: boolean, italic: boolean, strike: boolean, linkUrl: string,
  depth: number): MarkdownInline[] {
  const out: MarkdownInline[] = [];
  if (depth > 8) {
    appendSegment(out, text, bold, italic, strike, false, linkUrl);
    return out;
  }
  let buffer = '';
  const flush = (): void => {
    if (buffer.length > 0) {
      appendSegment(out, buffer, bold, italic, strike, false, linkUrl);
      buffer = '';
    }
  };
  let i = 0;
  while (i < text.length) {
    const ch = text.charAt(i);
    if (ch === '\\' && i + 1 < text.length && isEscapable(text.charAt(i + 1))) {
      buffer += text.charAt(i + 1);
      i += 2;
      continue;
    }
    if (ch === '\n') {
      flush();
      appendSegment(out, '\n', bold, italic, strike, false, linkUrl);
      i++;
      continue;
    }
    if (ch === '`') {
      const close = findClosingDelimiter(text, i + 1, '`');
      if (close > i) {
        flush();
        let codeText = text.substring(i + 1, close);
        if (codeText.length >= 2 && codeText.startsWith(' ') && codeText.endsWith(' ')) {
          codeText = codeText.substring(1, codeText.length - 1);
        }
        appendSegment(out, codeText, bold, italic, strike, true, linkUrl);
        i = close + 1;
        continue;
      }
    }
    if (ch === '!' && i + 1 < text.length && text.charAt(i + 1) === '[') {
      const imageMatch = parseLinkAt(text, i, true);
      if (imageMatch !== null) {
        flush();
        const label = imageMatch.label.length > 0 ? `[图片: ${imageMatch.label}]` : '[图片]';
        appendSegment(out, label, bold, italic, strike, false, imageMatch.url);
        i = imageMatch.end;
        continue;
      }
    }
    if (ch === '[') {
      const linkMatch = parseLinkAt(text, i, false);
      if (linkMatch !== null) {
        flush();
        const inner = scanInline(linkMatch.label, bold, italic, strike, linkMatch.url, depth + 1);
        for (let k = 0; k < inner.length; k++) {
          out.push(inner[k]);
        }
        i = linkMatch.end;
        continue;
      }
    }
    if (ch === '<') {
      const closeAngle = text.indexOf('>', i + 1);
      if (closeAngle > i + 1) {
        const candidate = text.substring(i + 1, closeAngle).trim();
        if (candidate.startsWith('http://') || candidate.startsWith('https://') ||
          candidate.startsWith('mailto:')) {
          flush();
          const display = candidate.startsWith('mailto:') ? candidate.substring(7) : candidate;
          appendSegment(out, display, bold, italic, strike, false, candidate);
          i = closeAngle + 1;
          continue;
        }
      }
    }
    if ((ch === 'h' && (text.startsWith('http://', i) || text.startsWith('https://', i))) &&
      (i === 0 || !isAlphaNumeric(text.charAt(i - 1)))) {
      let end = i;
      while (end < text.length) {
        const c = text.charAt(end);
        const code = c.charCodeAt(0);
        if (c === ' ' || c === '\n' || c === '\t' || c === '<' || c === '>' || c === '"' || code > 127) {
          break;
        }
        if (c === ')' || c === ']' || c === '，' || c === '。' || c === '；' || c === '：' || c === '！' ||
          c === '？') {
          break;
        }
        end++;
      }
      let url = text.substring(i, end);
      while (url.length > 0) {
        const lastChar = url.charAt(url.length - 1);
        if (lastChar === '.' || lastChar === ',' || lastChar === ';' || lastChar === ':' || lastChar === '!' ||
          lastChar === '?') {
          url = url.substring(0, url.length - 1);
          end--;
        } else {
          break;
        }
      }
      if (url.length > 0) {
        flush();
        appendSegment(out, url, bold, italic, strike, false, url);
        i = end;
        continue;
      }
    }
    if (ch === '~' && text.startsWith('~~', i)) {
      const close = findClosingDelimiter(text, i + 2, '~~');
      if (close > i + 2) {
        flush();
        const inner = scanInline(text.substring(i + 2, close), bold, italic, true, linkUrl, depth + 1);
        for (let k = 0; k < inner.length; k++) {
          out.push(inner[k]);
        }
        i = close + 2;
        continue;
      }
    }
    if ((ch === '*' || ch === '_') && !(ch === '_' && i > 0 && isAlphaNumeric(text.charAt(i - 1)))) {
      if (text.startsWith('***', i)) {
        const close = findClosingDelimiter(text, i + 3, '***');
        if (close > i + 3) {
          flush();
          const inner = scanInline(text.substring(i + 3, close), true, true, strike, linkUrl, depth + 1);
          for (let k = 0; k < inner.length; k++) {
            out.push(inner[k]);
          }
          i = close + 3;
          continue;
        }
      }
      const doubleDelim = ch === '*' ? '**' : '__';
      if (text.startsWith(doubleDelim, i)) {
        const close = findClosingDelimiter(text, i + 2, doubleDelim);
        if (close > i + 2) {
          flush();
          const inner = scanInline(text.substring(i + 2, close), true, italic, strike, linkUrl, depth + 1);
          for (let k = 0; k < inner.length; k++) {
            out.push(inner[k]);
          }
          i = close + 2;
          continue;
        }
      }
      const close = findClosingDelimiter(text, i + 1, ch);
      if (close > i + 1) {
        flush();
        const inner = scanInline(text.substring(i + 1, close), bold, true, strike, linkUrl, depth + 1);
        for (let k = 0; k < inner.length; k++) {
          out.push(inner[k]);
        }
        i = close + 1;
        continue;
      }
    }
    buffer += ch;
    i++;
  }
  flush();
  return out;
}

/**
 * 解析行内 Markdown。
 * @param text 行内文本。
 * @returns 行内片段列表。
 */
export function parseInlineMarkdown(text: string): MarkdownInline[] {
  return scanInline(text, false, false, false, '', 0);
}

function isHorizontalRule(trimmed: string): boolean {
  if (trimmed.length < 3) {
    return false;
  }
  if (/^(\*\s*){3,}$/.test(trimmed) || /^(-(\s)*){3,}$/.test(trimmed) || /^(_\s*){3,}$/.test(trimmed)) {
    return true;
  }
  return false;
}

function isFenceLine(trimmed: string, markerChar: string, minLength: number): boolean {
  if (trimmed.length < minLength) {
    return false;
  }
  for (let i = 0; i < trimmed.length; i++) {
    if (trimmed.charAt(i) !== markerChar) {
      return false;
    }
  }
  return true;
}

function matchListLine(line: string): ListMatch | null {
  const match = /^(\s*)([-*+]|\d+[.)])\s+(.*)$/.exec(line);
  if (match === null) {
    return null;
  }
  const indentText = match[1];
  const marker = match[2];
  const content = match[3];
  const indent = indentText.length;
  const isOrdered = /^\d+[.)]$/.test(marker);
  return new ListMatch(indent, marker, isOrdered, content);
}

function splitTableCells(line: string): string[] {
  let trimmed = line.trim();
  if (trimmed.startsWith('|')) {
    trimmed = trimmed.substring(1);
  }
  if (trimmed.endsWith('|') && !trimmed.endsWith('\\|')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  const cells: string[] = [];
  let current = '';
  for (let i = 0; i < trimmed.length; i++) {
    const ch = trimmed.charAt(i);
    if (ch === '\\' && i + 1 < trimmed.length && trimmed.charAt(i + 1) === '|') {
      current += '|';
      i++;
      continue;
    }
    if (ch === '|') {
      cells.push(current.trim());
      current = '';
      continue;
    }
    current += ch;
  }
  cells.push(current.trim());
  return cells;
}

function isTableDelimiter(line: string): boolean {
  if (line.indexOf('|') < 0) {
    return false;
  }
  const cells = splitTableCells(line);
  if (cells.length === 0) {
    return false;
  }
  for (let i = 0; i < cells.length; i++) {
    const cell = cells[i].trim();
    if (!/^:?-{3,}:?$/.test(cell)) {
      return false;
    }
  }
  return true;
}

function isTableStart(lines: string[], index: number): boolean {
  if (index + 1 >= lines.length) {
    return false;
  }
  if (lines[index].indexOf('|') < 0 || !isTableDelimiter(lines[index + 1])) {
    return false;
  }
  const headerCells = splitTableCells(lines[index]);
  const delimiterCells = splitTableCells(lines[index + 1]);
  return headerCells.length === delimiterCells.length;
}

function fenceMatch(trimmed: string): RegExpExecArray | null {
  return /^(`{3,}|~{3,})\s*([^\s`]*)/.exec(trimmed);
}

function headingMatch(trimmed: string): RegExpExecArray | null {
  return /^(#{1,6})\s+(.*)$/.exec(trimmed);
}

function isBlockStart(lines: string[], index: number): boolean {
  const trimmed = lines[index].trim();
  if (trimmed.length === 0) {
    return true;
  }
  if (fenceMatch(trimmed) !== null) {
    return true;
  }
  if (headingMatch(trimmed) !== null) {
    return true;
  }
  if (isHorizontalRule(trimmed)) {
    return true;
  }
  if (trimmed.startsWith('>')) {
    return true;
  }
  if (matchListLine(lines[index]) !== null) {
    return true;
  }
  if (isTableStart(lines, index)) {
    return true;
  }
  return false;
}

function tryParseImageLine(text: string): MarkdownBlock | null {
  const match = /^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)$/.exec(text.trim());
  if (match === null) {
    return null;
  }
  const block = new MarkdownBlock(MarkdownBlockType.IMAGE);
  block.text = match[1];
  block.url = match[2];
  return block;
}

/**
 * 解析 Markdown 文档为块节点列表。
 * @param source Markdown 文本。
 * @param depth 递归深度（用于引用块嵌套保护）。
 * @returns 块节点列表。
 */
export function parseMarkdown(source: string, depth: number = 0): MarkdownBlock[] {
  if (depth > 4) {
    const fallback = new MarkdownBlock(MarkdownBlockType.PARAGRAPH);
    fallback.text = source;
    return [fallback];
  }
  const normalized = source.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
  const lines = normalized.split('\n');
  const blocks: MarkdownBlock[] = [];
  let index = 0;
  while (index < lines.length) {
    const line = lines[index];
    if (line.trim().length === 0) {
      index++;
      continue;
    }
    const trimmed = line.trim();

    // 1) 围栏代码块
    const fence = fenceMatch(trimmed);
    if (fence !== null) {
      const fenceToken = fence[1];
      const markerChar = fenceToken.charAt(0);
      const minLength = fenceToken.length;
      const language = fence.length > 2 ? fence[2].trim() : '';
      index++;
      const codeLines: string[] = [];
      while (index < lines.length) {
        const candidate = lines[index];
        if (isFenceLine(candidate.trim(), markerChar, minLength)) {
          index++;
          break;
        }
        codeLines.push(candidate);
        index++;
      }
      const block = new MarkdownBlock(MarkdownBlockType.CODE);
      block.language = language;
      block.code = codeLines.join('\n');
      blocks.push(block);
      continue;
    }

    // 2) ATX 标题
    const heading = headingMatch(trimmed);
    if (heading !== null) {
      let headingText = heading[2].trim();
      headingText = headingText.replace(/\s+#+\s*$/, '');
      const block = new MarkdownBlock(MarkdownBlockType.HEADING);
      block.level = heading[1].length;
      block.text = headingText;
      blocks.push(block);
      index++;
      continue;
    }

    // 3) 分隔线
    if (isHorizontalRule(trimmed)) {
      blocks.push(new MarkdownBlock(MarkdownBlockType.RULE));
      index++;
      continue;
    }

    // 4) 引用块
    if (trimmed.startsWith('>')) {
      const innerLines: string[] = [];
      while (index < lines.length) {
        const currentTrimmed = lines[index].trim();
        if (currentTrimmed.startsWith('>')) {
          let content = currentTrimmed.substring(1);
          if (content.startsWith(' ')) {
            content = content.substring(1);
          }
          innerLines.push(content);
          index++;
          continue;
        }
        if (currentTrimmed.length === 0 && index + 1 < lines.length &&
          lines[index + 1].trim().startsWith('>')) {
          innerLines.push('');
          index++;
          continue;
        }
        break;
      }
      const block = new MarkdownBlock(MarkdownBlockType.QUOTE);
      block.nested = parseMarkdown(innerLines.join('\n'), depth + 1);
      blocks.push(block);
      continue;
    }

    // 5) 表格
    if (isTableStart(lines, index)) {
      const headers = splitTableCells(lines[index]);
      const delimiterCells = splitTableCells(lines[index + 1]);
      const aligns: string[] = [];
      for (let i = 0; i < delimiterCells.length; i++) {
        const cell = delimiterCells[i].trim();
        if (cell.startsWith(':') && cell.endsWith(':')) {
          aligns.push('center');
        } else if (cell.endsWith(':')) {
          aligns.push('right');
        } else if (cell.startsWith(':')) {
          aligns.push('left');
        } else {
          aligns.push('');
        }
      }
      index += 2;
      const rows: Array<Array<string>> = [];
      while (index < lines.length) {
        const rowLine = lines[index];
        if (rowLine.trim().length === 0 || rowLine.indexOf('|') < 0) {
          break;
        }
        const cells = splitTableCells(rowLine);
        const padded: string[] = [];
        for (let c = 0; c < headers.length; c++) {
          padded.push(c < cells.length ? cells[c] : '');
        }
        rows.push(padded);
        index++;
      }
      const block = new MarkdownBlock(MarkdownBlockType.TABLE);
      block.headers = headers;
      block.aligns = aligns;
      block.rows = rows;
      blocks.push(block);
      continue;
    }

    // 6) 列表
    const listProbe = matchListLine(line);
    if (listProbe !== null) {
      const items: MarkdownListItem[] = [];
      const indentStack: number[] = [];
      let currentItem: MarkdownListItem | null = null;
      while (index < lines.length) {
        const currentLine = lines[index];
        if (currentLine.trim().length === 0) {
          let next = index + 1;
          while (next < lines.length && lines[next].trim().length === 0) {
            next++;
          }
          if (next >= lines.length) {
            break;
          }
          const nextMatch = matchListLine(lines[next]);
          const nextIndented = lines[next].startsWith('  ') || lines[next].startsWith('\t');
          if (nextMatch === null && !nextIndented) {
            break;
          }
          if (nextMatch === null && currentItem === null) {
            break;
          }
          index = next;
          continue;
        }
        const match = matchListLine(currentLine);
        if (match !== null) {
          while (indentStack.length > 0 && indentStack[indentStack.length - 1] >= match.indent) {
            indentStack.pop();
          }
          const itemDepth = indentStack.length;
          indentStack.push(match.indent);
          let itemText = match.content.trim();
          let checked = -1;
          const taskMatch = /^\[([ xX])\]\s+(.*)$/.exec(itemText);
          if (taskMatch !== null) {
            checked = taskMatch[1].toLowerCase() === 'x' ? 1 : 0;
            itemText = taskMatch[2].trim();
          }
          const item = new MarkdownListItem(match.ordered, match.ordered ? match.marker : '', itemDepth,
            checked, itemText);
          items.push(item);
          currentItem = item;
          index++;
          continue;
        }
        if (currentItem !== null && (currentLine.startsWith('  ') || currentLine.startsWith('\t'))) {
          currentItem.text += `\n${currentLine.trim()}`;
          index++;
          continue;
        }
        break;
      }
      const block = new MarkdownBlock(MarkdownBlockType.LIST);
      block.items = items;
      blocks.push(block);
      continue;
    }

    // 7) 段落 / 独立图片
    const paragraphLines: string[] = [];
    while (index < lines.length) {
      const currentLine = lines[index];
      if (currentLine.trim().length === 0) {
        break;
      }
      if (paragraphLines.length > 0 && isBlockStart(lines, index)) {
        break;
      }
      let paragraphLine = currentLine.trim();
      if (paragraphLine.endsWith('\\')) {
        paragraphLine = paragraphLine.substring(0, paragraphLine.length - 1).replace(/\s+$/, '');
      }
      paragraphLines.push(paragraphLine);
      index++;
    }
    const paragraphText = paragraphLines.join('\n');
    const imageBlock = paragraphLines.length === 1 ? tryParseImageLine(paragraphText) : null;
    if (imageBlock !== null) {
      blocks.push(imageBlock);
    } else {
      const block = new MarkdownBlock(MarkdownBlockType.PARAGRAPH);
      block.text = paragraphText;
      blocks.push(block);
    }
  }
  return blocks;
}
