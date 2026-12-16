export const UI_PAPER: string = '#E9E2D2';
export const UI_PAPER_LIGHT: string = '#F7F2E6';
export const UI_INK: string = '#171717';
export const UI_INK_SOFT: string = '#3D3A34';
export const UI_MUTED: string = '#716C60';
export const UI_RED: string = '#D42A1E';
export const UI_RED_DARK: string = '#A31D13';
export const UI_LINE_SOFT: string = '#BDB4A0';
export const UI_ON_INK: string = '#F7F2E6';

/**
 * 将序号格式化为两位数字。
 * @param index 从 1 开始的序号。
 * @returns 两位序号文本。
 */
export function formatIndex(index: number): string {
  return index < 10 ? `0${index}` : `${index}`;
}
