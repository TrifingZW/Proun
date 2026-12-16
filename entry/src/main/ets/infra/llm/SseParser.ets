/**
 * 增量 SSE 解析器，处理任意分片的响应文本。
 */
export class SseParser {
  private buffer: string = '';
  private dataLines: string[] = [];

  /**
   * 追加一段响应文本。
   * @param chunk 新到达的文本片段。
   * @returns 已完整的事件 data 负载列表。
   */
  push(chunk: string): string[] {
    this.buffer += chunk;
    const payloads: string[] = [];
    let newlineIndex = this.buffer.indexOf('\n');
    while (newlineIndex >= 0) {
      let line = this.buffer.substring(0, newlineIndex);
      this.buffer = this.buffer.substring(newlineIndex + 1);
      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }
      this.processLine(line, payloads);
      newlineIndex = this.buffer.indexOf('\n');
    }
    return payloads;
  }

  /**
   * 结束解析，处理尾部残留的行与未以空行结束的事件。
   * @returns 剩余的事件 data 负载列表。
   */
  finish(): string[] {
    const payloads: string[] = [];
    if (this.buffer.length > 0) {
      let line = this.buffer;
      this.buffer = '';
      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }
      this.processLine(line, payloads);
    }
    this.dispatch(payloads);
    return payloads;
  }

  /**
   * 处理一行 SSE 文本。
   * @param line 单行内容。
   * @param payloads 输出事件列表。
   */
  private processLine(line: string, payloads: string[]): void {
    if (line.length === 0) {
      this.dispatch(payloads);
      return;
    }
    if (line.startsWith(':')) {
      return;
    }
    if (line.startsWith('data:')) {
      let data = line.substring(5);
      if (data.startsWith(' ')) {
        data = data.substring(1);
      }
      this.dataLines.push(data);
    }
  }

  /**
   * 汇总当前累积的 data 行并清空缓冲。
   * @param payloads 输出事件列表。
   */
  private dispatch(payloads: string[]): void {
    if (this.dataLines.length === 0) {
      return;
    }
    const joined = this.dataLines.join('\n');
    this.dataLines = [];
    if (joined.length > 0) {
      payloads.push(joined);
    }
  }
}
