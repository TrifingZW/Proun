export const LAUNCH_TASK_EVENT: string = 'proun_launch_task';

/**
 * 跨页面传递系统提醒/通知点击携带的任务 ID，单次消费后清空。
 */
export class LaunchIntent {
  private static pendingTaskId: string = '';

  /**
   * 记录待打开的任务 ID。
   * @param taskId 任务 ID。
   */
  static setTaskId(taskId: string): void {
    if (taskId.length > 0) {
      LaunchIntent.pendingTaskId = taskId;
    }
  }

  /**
   * 读取并清空待打开的任务 ID。
   * @returns 任务 ID，无待处理值时返回空字符串。
   */
  static consumeTaskId(): string {
    const taskId = LaunchIntent.pendingTaskId;
    LaunchIntent.pendingTaskId = '';
    return taskId;
  }
}
