let idCounter: number = 0;

/**
 * 生成带前缀的本地唯一 ID。
 * @param prefix 业务前缀。
 * @returns 唯一标识符。
 */
export function newId(prefix: string): string {
  idCounter++;
  const time = Date.now().toString(36);
  const random = Math.floor(Math.random() * 0xffffff).toString(36);
  return `${prefix}_${time}${idCounter.toString(36)}${random}`;
}
