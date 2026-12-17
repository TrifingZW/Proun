import { TaskRule } from './Task';
import { WatchSpec } from '../watch/WatchModels';

/**
 * 创建委托任务的能力接口，注入 delegate_task 工具上下文。
 */
export interface TaskGateway {
  /**
   * 创建并调度一个委托任务。
   * @param goal 到点后执行的指令。
   * @param rule 触发规则。
   * @returns 面向模型的结果描述。
   */
  createTask(goal: string, rule: TaskRule): Promise<string>;

  /**
   * 创建每日关注任务。
   * @param topic 关注主题。
   * @param spec 关注来源配置。
   * @param rule 触发规则（每日）。
   * @returns 面向模型的结果描述。
   */
  createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string>;

  /**
   * 生成任务列表摘要。
   * @returns 任务列表文本。
   */
  listTasksSummary(): Promise<string>;

  /**
   * 生成指定任务的结果与关注摘要历史文本。
   * @param taskId 任务 ID。
   * @returns 任务结果文本。
   */
  getTaskResultSummary(taskId: string): Promise<string>;

  /**
   * 取消尚未结束的任务。
   * @param taskId 任务 ID。
   */
  cancelTask(taskId: string): Promise<void>;

  /**
   * 立即执行待触发或失败的任务。
   * @param taskId 任务 ID。
   */
  runNow(taskId: string): Promise<void>;

  /**
   * 重试失败的任务。
   * @param taskId 任务 ID。
   */
  retryTask(taskId: string): Promise<void>;

  /**
   * 删除终态或失败任务及其关联会话。
   * @param taskId 任务 ID。
   */
  deleteTask(taskId: string): Promise<void>;
}
