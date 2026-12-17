/**
 * 解码常见 HTML/XML 实体。
 * @param input 输入文本。
 * @returns 解码后的文本。
 */
export function decodeHtmlEntities(input: string): string {
  if (input.indexOf('&') < 0) {
    return input;
  }
  let result = '';
  let index = 0;
  while (index < input.length) {
    const amp = input.indexOf('&', index);
    if (amp < 0) {
      result += input.substring(index);
      break;
    }
    result += input.substring(index, amp);
    const semi = input.indexOf(';', amp);
    if (semi < 0 || semi - amp > 12) {
      result += '&';
      index = amp + 1;
      continue;
    }
    const entity = input.substring(amp + 1, semi);
    let decoded = '';
    if (entity === 'amp') {
      decoded = '&';
    } else if (entity === 'lt') {
      decoded = '<';
    } else if (entity === 'gt') {
      decoded = '>';
    } else if (entity === 'quot') {
      decoded = '"';
    } else if (entity === 'apos') {
      decoded = '\'';
    } else if (entity === 'nbsp' || entity === '#160') {
      decoded = ' ';
    } else if (entity.startsWith('#x') || entity.startsWith('#X')) {
      const code = parseInt(entity.substring(2), 16);
      decoded = Number.isNaN(code) ? '' : String.fromCharCode(code);
    } else if (entity.startsWith('#')) {
      const code = parseInt(entity.substring(1), 10);
      decoded = Number.isNaN(code) ? '' : String.fromCharCode(code);
    }
    if (decoded.length > 0 || entity === 'nbsp') {
      result += decoded;
      index = semi + 1;
    } else {
      result += input.substring(amp, semi + 1);
      index = semi + 1;
    }
  }
  return result;
}

/**
 * 将 HTML 转为纯文本并截断。
 * @param html HTML 文本。
 * @param maxChars 最大字符数，<=0 不截断。
 * @returns 纯文本。
 */
export function htmlToText(html: string, maxChars: number = 600): string {
  let text = html;
  text = text.replace(/<!--[\s\S]*?-->/g, ' ');
  text = text.replace(/<script\b[\s\S]*?<\/script>/gi, ' ');
  text = text.replace(/<style\b[\s\S]*?<\/style>/gi, ' ');
  text = text.replace(/<[^>]+>/g, ' ');
  text = decodeHtmlEntities(text);
  text = text.replace(/\s+/g, ' ').trim();
  if (maxChars > 0 && text.length > maxChars) {
    text = `${text.substring(0, maxChars).trim()}…`;
  }
  return text;
}
