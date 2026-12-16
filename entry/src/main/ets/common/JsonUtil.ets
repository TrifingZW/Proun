/**
 * 防御式 JSON 读取工具，隔离弱类型的外部 JSON 与领域模型。
 */

/**
 * 判断值是否为非数组的普通对象。
 * @param value 待检查的值。
 * @returns 是对象时返回 true。
 */
export function isRecord(value: Object | null | undefined): boolean {
  if (value === null || value === undefined) {
    return false;
  }
  if (Array.isArray(value)) {
    return false;
  }
  return typeof value === 'object';
}

/**
 * 将值转换为字符串键对象，非对象返回 null。
 * @param value 待转换的值。
 * @returns 对象记录或 null。
 */
export function asRecord(value: Object | null | undefined): Record<string, Object> | null {
  if (!isRecord(value)) {
    return null;
  }
  return value as Record<string, Object>;
}

/**
 * 解析 JSON 对象字符串，失败时抛出异常。
 * @param text JSON 文本。
 * @returns 解析得到的对象记录。
 */
export function parseJsonObject(text: string): Record<string, Object> {
  const parsed: Object = JSON.parse(text) as Object;
  const record = asRecord(parsed);
  if (record === null) {
    throw new Error('响应不是有效的 JSON 对象');
  }
  return record;
}

/**
 * 安全解析 JSON 对象字符串，失败时返回 null。
 * @param text JSON 文本。
 * @returns 解析结果或 null。
 */
export function tryParseJsonObject(text: string): Record<string, Object> | null {
  try {
    return parseJsonObject(text);
  } catch (err) {
    return null;
  }
}

/**
 * 读取对象的原始字段值。
 * @param record 源对象。
 * @param key 字段名。
 * @returns 字段值，不存在或为 null 时返回 null。
 */
export function readField(record: Record<string, Object> | null, key: string): Object | null {
  if (record === null) {
    return null;
  }
  const value: Object = record[key];
  if (value === undefined || value === null) {
    return null;
  }
  return value;
}

/**
 * 读取字符串字段。
 * @param record 源对象。
 * @param key 字段名。
 * @param fallback 缺省值。
 * @returns 字符串值或缺省值。
 */
export function readString(record: Record<string, Object> | null, key: string, fallback: string = ''): string {
  const value = readField(record, key);
  if (typeof value === 'string') {
    return value;
  }
  return fallback;
}

/**
 * 读取数字字段。
 * @param record 源对象。
 * @param key 字段名。
 * @param fallback 缺省值。
 * @returns 数字值或缺省值。
 */
export function readNumber(record: Record<string, Object> | null, key: string, fallback: number = 0): number {
  const value = readField(record, key);
  if (typeof value === 'number') {
    if (!Number.isNaN(value)) {
      return value;
    }
  }
  return fallback;
}

/**
 * 读取布尔字段。
 * @param record 源对象。
 * @param key 字段名。
 * @param fallback 缺省值。
 * @returns 布尔值或缺省值。
 */
export function readBoolean(record: Record<string, Object> | null, key: string, fallback: boolean = false): boolean {
  const value = readField(record, key);
  if (typeof value === 'boolean') {
    return value;
  }
  return fallback;
}

/**
 * 读取嵌套对象字段。
 * @param record 源对象。
 * @param key 字段名。
 * @returns 嵌套对象或 null。
 */
export function readRecord(record: Record<string, Object> | null, key: string): Record<string, Object> | null {
  return asRecord(readField(record, key));
}

/**
 * 读取对象数组字段，非数组返回空数组。
 * @param record 源对象。
 * @param key 字段名。
 * @returns 数组内容。
 */
export function readArray(record: Record<string, Object> | null, key: string): Object[] {
  const value = readField(record, key);
  if (Array.isArray(value)) {
    return value as Object[];
  }
  return [];
}

/**
 * 读取字符串数组字段，忽略非字符串元素。
 * @param record 源对象。
 * @param key 字段名。
 * @returns 字符串数组。
 */
export function readStringArray(record: Record<string, Object> | null, key: string): string[] {
  const items = readArray(record, key);
  const result: string[] = [];
  for (let i = 0; i < items.length; i++) {
    if (typeof items[i] === 'string') {
      result.push(items[i] as string);
    }
  }
  return result;
}
