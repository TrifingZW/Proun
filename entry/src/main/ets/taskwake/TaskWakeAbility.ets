import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PROUN_BUNDLE_NAME, TASK_WAKE_ABILITY_NAME } from '../common/AppConstants';
import { AppServices } from '../service/AppServices';

const DOMAIN: number = 0x0000;
const TAG: string = 'ProunTaskWake';

/**
 * 延迟任务调度回调：系统触发后台周期扫描时，抢占并执行到期委托任务。
 */
export default class TaskWakeAbility extends WorkSchedulerExtensionAbility {
  /**
   * 系统开始调度延迟任务。
   * @param work 工作描述。
   */
  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'TaskWakeAbility onWorkStart');
    this.runBackgroundCycle(work.workId);
  }

  /**
   * 系统停止调度延迟任务。
   * @param work 工作描述。
   */
  onWorkStop(work: workScheduler.WorkInfo): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'TaskWakeAbility onWorkStop');
  }

  /**
   * 执行后台任务周期并结束本次 work。
   * @param workId 工作 ID。
   */
  private async runBackgroundCycle(workId: number): Promise<void> {
    try {
      const services = await AppServices.create(this.context);
      await services.taskService.handleBackgroundWake();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Background cycle failed: %{public}s', JSON.stringify(err));
    } finally {
      try {
        const work: workScheduler.WorkInfo = {
          workId: workId,
          bundleName: PROUN_BUNDLE_NAME,
          abilityName: TASK_WAKE_ABILITY_NAME
        };
        workScheduler.stopWork(work, true);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'stopWork failed: %{public}s', JSON.stringify(err));
      }
    }
  }
}
