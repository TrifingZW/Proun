/**
 * 工具元数据：用于工具包选择、风险分级与上下文路由。
 */
export class ToolMeta {
  category: string;
  packId: string;
  readOnly: boolean;
  requiresForeground: boolean;
  keywords: string[];

  constructor(category: string, packId: string, readOnly: boolean = false,
    requiresForeground: boolean = false, keywords: string[] = []) {
    this.category = category;
    this.packId = packId;
    this.readOnly = readOnly;
    this.requiresForeground = requiresForeground;
    this.keywords = keywords;
  }
}
