/**
 * 表示操作被用户取消的错误。
 */
export class CancelledError extends Error {
  constructor(message: string = '操作已取消') {
    super(message);
    this.name = 'CancelledError';
  }
}

export type CancelListener = () => void;

/**
 * 可传递的取消令牌，用于中断网络请求、工具确认与智能体循环。
 */
export class CancelToken {
  private cancelledFlag: boolean = false;
  private listeners: CancelListener[] = [];

  /**
   * 是否已取消。
   */
  get cancelled(): boolean {
    return this.cancelledFlag;
  }

  /**
   * 注册取消监听；若已取消会立即触发。
   * @param listener 取消回调。
   */
  onCancel(listener: CancelListener): void {
    if (this.cancelledFlag) {
      try {
        listener();
      } catch (err) {
      }
      return;
    }
    this.listeners.push(listener);
  }

  /**
   * 触发取消，所有监听只调用一次。
   */
  cancel(): void {
    if (this.cancelledFlag) {
      return;
    }
    this.cancelledFlag = true;
    const pending = this.listeners;
    this.listeners = [];
    for (let i = 0; i < pending.length; i++) {
      try {
        pending[i]();
      } catch (err) {
      }
    }
  }

  /**
   * 已取消时抛出 CancelledError。
   */
  throwIfCancelled(): void {
    if (this.cancelledFlag) {
      throw new CancelledError();
    }
  }
}

/**
 * 提取异常的可读信息。
 * @param err 捕获到的异常对象。
 * @returns 错误描述。
 */
export function errorMessage(err: Object): string {
  if (err instanceof Error) {
    return err.message.length > 0 ? err.message : err.name;
  }
  const record = err as Record<string, Object>;
  const message = record['message'];
  if (typeof message === 'string' && message.length > 0) {
    return message;
  }
  return String(err);
}
