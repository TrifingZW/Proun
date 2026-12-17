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
}
