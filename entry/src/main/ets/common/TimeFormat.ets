const WEEK_NAMES: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/**
 * 两位补零。
 * @param value 非负整数。
 * @returns 补零后的字符串。
 */
export function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

/**
 * 格式化本地时间为 YYYY-MM-DD HH:mm。
 * @param timestamp 毫秒时间戳。
 * @returns 格式化文本。
 */
export function formatDateTime(timestamp: number): string {
  const date = new Date(timestamp);
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ` +
    `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

/**
 * 生成供模型参考的当前本地时间描述。
 * @param now 当前时间。
 * @returns 包含日期、星期与时区偏移的文本。
 */
export function describeLocalNow(now: Date): string {
  const offsetMinutes = -now.getTimezoneOffset();
  const sign = offsetMinutes >= 0 ? '+' : '-';
  const absMinutes = Math.abs(offsetMinutes);
  const zone = `UTC${sign}${pad2(Math.floor(absMinutes / 60))}:${pad2(absMinutes % 60)}`;
  return `${now.getFullYear()}-${pad2(now.getMonth() + 1)}-${pad2(now.getDate())} ` +
    `${pad2(now.getHours())}:${pad2(now.getMinutes())}:${pad2(now.getSeconds())} ` +
    `星期${WEEK_NAMES[now.getDay()]}（${zone}）`;
}
