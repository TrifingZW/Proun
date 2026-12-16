/**
 * 向模型声明的工具定义。
 */
export class ToolDefinition {
  name: string;
  description: string;
  parameters: Record<string, Object>;

  constructor(name: string, description: string, parameters: Record<string, Object>) {
    this.name = name;
    this.description = description;
    this.parameters = parameters;
  }
}

/**
 * 工具执行结果，通过统一的成功标志与文本观察值反馈给模型与 UI。
 */
export class ToolResult {
  ok: boolean;
  content: string;

  constructor(ok: boolean, content: string) {
    this.ok = ok;
    this.content = content;
  }

  /**
   * 构造成功结果。
   * @param content 返回给模型与用户的文本。
   * @returns 成功结果。
   */
  static success(content: string): ToolResult {
    return new ToolResult(true, content);
  }

  /**
   * 构造失败结果。
   * @param content 错误说明。
   * @returns 失败结果。
   */
  static failure(content: string): ToolResult {
    return new ToolResult(false, content);
  }
}
