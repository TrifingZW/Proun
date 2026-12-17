import { common, Want, wantAgent } from '@kit.AbilityKit';
import { reminderAgentManager, workScheduler } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { ENTRY_ABILITY_NAME, PROUN_BUNDLE_NAME, TASK_WAKE_ABILITY_NAME } from '../../common/AppConstants';
import { Task } from '../../domain/tasks/Task';
import { TaskKind } from '../../domain/tasks/Task';
import { TaskScheduler } from '../../domain/tasks/TaskPorts';

const TASK_WORK_ID: number = 20261217;
const WORK_REPEAT_CYCLE_MS: number = 20 * 60 * 1000;
const REMINDER_RING_DURATION: number = 5;

/**
 * 鸿蒙实现的任务调度器：系统提醒、WorkScheduler 周期唤醒与本地通知。
 */
export class HarmonyTaskScheduler implements TaskScheduler {
  private context: common.Context;

  constructor(context: common.Context) {
    this.context = context;
  }

  /**
   * 生成稳定的正整数哈希，用于通知/请求码。
   * @param text 输入文本。
   * @returns 正整数。
   */
  private hashCode(text: string): number {
    let hash = 0;
    for (let i = 0; i < text.length; i++) {
      hash = (hash * 31 + text.charCodeAt(i)) & 0x7fffffff;
    }
    return hash;
  }

  /**
   * 为任务发布精确时间的系统提醒并附带点击启动参数。
   * @param task 任务。
   * @returns 提醒 ID，失败返回 -1。
   */
  async scheduleTask(task: Task): Promise<number> {
    if (task.kind === TaskKind.WATCH || task.dueAt <= Date.now()) {
      return -1;
    }
    try {
      const date = new Date(task.dueAt);
      const parameters: Record<string, Object> = {};
      parameters['taskId'] = task.id;
      const target: reminderAgentManager.WantAgent = {
        pkgName: PROUN_BUNDLE_NAME,
        abilityName: ENTRY_ABILITY_NAME,
        parameters: parameters
      };
      const request: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: date.getFullYear(),
          month: date.getMonth() + 1,
          day: date.getDate(),
          hour: date.getHours(),
          minute: date.getMinutes(),
          second: 0
        },
        title: 'Proun 委托任务',
        content: '有一个委托任务到期，点击查看并处理。',
        ringDuration: REMINDER_RING_DURATION,
        snoozeTimes: 0,
        wantAgent: target
      };
      return await reminderAgentManager.publishReminder(request);
    } catch (err) {
      return -1;
    }
  }

  async cancelReminder(reminderId: number): Promise<void> {
    if (reminderId < 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId);
    } catch (err) {
    }
  }

  /**
   * 构造后台周期工作描述。
   * @returns WorkInfo。
   */
  private buildWorkInfo(): workScheduler.WorkInfo {
    const work: workScheduler.WorkInfo = {
      workId: TASK_WORK_ID,
      bundleName: PROUN_BUNDLE_NAME,
      abilityName: TASK_WAKE_ABILITY_NAME,
      isPersisted: true,
      isRepeat: true,
      repeatCycleTime: WORK_REPEAT_CYCLE_MS,
      networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY
    };
    return work;
  }

  async setBackgroundWorkEnabled(enabled: boolean): Promise<void> {
    try {
      const work = this.buildWorkInfo();
      if (enabled) {
        workScheduler.startWork(work);
      } else {
        workScheduler.stopWork(work, true);
      }
    } catch (err) {
    }
  }

  /**
   * 发布任务状态通知并附带点击打开任务详情的参数。
   * @param task 任务。
   * @param title 通知标题。
   * @param text 通知正文。
   */
  async publishTaskNotice(task: Task, title: string, text: string): Promise<void> {
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        return;
      }
      const parameters: Record<string, Object> = {};
      parameters['taskId'] = task.id;
      const want: Want = {
        bundleName: PROUN_BUNDLE_NAME,
        abilityName: ENTRY_ABILITY_NAME,
        parameters: parameters
      };
      const wants: Want[] = [want];
      const info: wantAgent.WantAgentInfo = {
        wants: wants,
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: this.hashCode(task.id),
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent = await wantAgent.getWantAgent(info);
      const content: notificationManager.NotificationContent = {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: text
        }
      };
      const request: notificationManager.NotificationRequest = {
        id: this.hashCode(task.id),
        content: content,
        wantAgent: agent
      };
      await notificationManager.publish(request);
    } catch (err) {
    }
  }
}
