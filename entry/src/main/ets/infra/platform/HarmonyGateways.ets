import { common, Want } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { errorMessage } from '../../common/CancelToken';
import { formatDateTime, pad2 } from '../../common/TimeFormat';
import { TaskGateway } from '../../domain/tasks/TaskGateway';
import { ReminderGateway, TelephonyGateway, ToolRunContext } from '../../domain/tools/AgentTool';
import { DeviceGateway } from '../../domain/tools/DeviceGateway';
import { NoteGateway } from '../../domain/tools/NoteGateway';
import { PermissionGateway } from '../../domain/tools/PermissionGateway';
import { FeedGateway, SearchGateway } from '../../domain/watch/WatchPorts';
import { call } from '@kit.TelephonyKit';

const REMINDER_RING_DURATION_SECONDS: number = 30;
const REMINDER_SNOOZE_TIMES: number = 1;
const REMINDER_TIME_INTERVAL_SECONDS: number = 300;

/**
 * 将平台异常包装为带错误码的可读错误。
 * @param prefix 操作描述。
 * @param err 原始异常。
 * @returns 可读错误。
 */
function platformError(prefix: string, err: Object): Error {
  let detail = errorMessage(err);
  const record = err as Record<string, Object>;
  const code = record['code'];
  if (typeof code === 'number') {
    detail = `${detail}（错误码 ${code}）`;
  }
  return new Error(`${prefix}：${detail}`);
}

/**
 * 鸿蒙代理提醒网关：通过 reminderAgentManager 发布一次性或每日重复闹钟提醒。
 */
export class HarmonyReminderGateway implements ReminderGateway {
  /**
   * 发布闹钟提醒。
   * @param hour 小时（0-23）。
   * @param minute 分钟（0-59）。
   * @param dayOffset 日期偏移；-1 表示自动。
   * @param repeatDaily 是否每天重复。
   * @param label 闹钟标签。
   * @returns 结果描述。
   */
  async scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string> {
    const title = label.length > 0 ? label : '闹钟';
    try {
      if (repeatDaily) {
        const request: reminderAgentManager.ReminderRequestAlarm = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
          hour: hour,
          minute: minute,
          daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
          title: title,
          content: '闹钟时间到',
          ringDuration: REMINDER_RING_DURATION_SECONDS,
          snoozeTimes: REMINDER_SNOOZE_TIMES,
          timeInterval: REMINDER_TIME_INTERVAL_SECONDS
        };
        const reminderId = await reminderAgentManager.publishReminder(request);
        return `已创建每天 ${pad2(hour)}:${pad2(minute)} 重复的闹钟提醒（ID：${reminderId}）。`;
      }

      const now = new Date();
      let target: Date;
      if (dayOffset < 0) {
        target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), hour, minute, 0, 0);
        if (target.getTime() <= now.getTime()) {
          target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, hour, minute, 0, 0);
        }
      } else {
        target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + dayOffset, hour, minute, 0, 0);
        if (target.getTime() <= now.getTime()) {
          throw new Error('指定的提醒时间已经过去，请改用未来的时间');
        }
      }
      const request: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: target.getFullYear(),
          month: target.getMonth() + 1,
          day: target.getDate(),
          hour: hour,
          minute: minute,
          second: 0
        },
        title: title,
        content: '闹钟时间到',
        ringDuration: REMINDER_RING_DURATION_SECONDS,
        snoozeTimes: REMINDER_SNOOZE_TIMES,
        timeInterval: REMINDER_TIME_INTERVAL_SECONDS
      };
      const reminderId = await reminderAgentManager.publishReminder(request);
      return `已设置一次性的闹钟提醒，触发时间：${formatDateTime(target.getTime())}（ID：${reminderId}）。`;
    } catch (err) {
      throw platformError('发布闹钟提醒失败', err as Object);
    }
  }
}

/**
 * 鸿蒙电话与短信网关：拉起系统界面并如实返回需要用户确认的状态。
 */
export class HarmonyTelephonyGateway implements TelephonyGateway {
  private context: common.Context;

  constructor(context: common.Context) {
    this.context = context;
  }

  /**
   * 拉起系统通话界面并填入号码。
   * @param number 已规范化的电话号码。
   * @returns 结果描述。
   */
  async openCall(number: string): Promise<string> {
    try {
      await call.makeCall(this.context as common.UIAbilityContext, number);
      return `已打开系统通话界面，号码 ${number}。需要用户在系统界面中确认后才会拨出，电话尚未接通。`;
    } catch (err) {
      throw platformError('打开通话界面失败', err as Object);
    }
  }

  /**
   * 拉起系统短信编辑界面并携带短信内容。
   * @param number 收件人号码。
   * @param message 短信内容。
   * @returns 结果描述。
   */
  async openSmsComposer(number: string, message: string): Promise<string> {
    const parameters: Record<string, Object> = {};
    parameters['ohos.telephony.sms.body'] = message;
    const want: Want = {
      action: 'ohos.want.action.sendToData',
      uri: `sms:${number}`,
      parameters: parameters
    };
    try {
      await (this.context as common.UIAbilityContext).startAbility(want);
      return `已打开系统短信编辑界面，收件人 ${number}，并提交了短信内容。需要用户在系统界面中确认并点击发送，应用无法静默发送，短信尚未发出。`;
    } catch (err) {
      throw platformError('打开短信编辑界面失败', err as Object);
    }
  }
}

/**
 * 默认工具执行上下文，注入真实系统网关与设备时钟。
 */
export class DefaultToolRunContext implements ToolRunContext {
  readonly reminders: ReminderGateway;
  readonly telephony: TelephonyGateway;
  readonly tasks: TaskGateway;
  readonly permissions?: PermissionGateway;
  readonly notes?: NoteGateway;
  readonly device?: DeviceGateway;
  readonly search?: SearchGateway;
  readonly feeds?: FeedGateway;

  constructor(context: common.Context, taskGateway: TaskGateway, device?: DeviceGateway,
    notes?: NoteGateway, search?: SearchGateway, feeds?: FeedGateway, permissions?: PermissionGateway) {
    this.reminders = new HarmonyReminderGateway();
    this.telephony = new HarmonyTelephonyGateway(context);
    this.tasks = taskGateway;
    this.device = device;
    this.notes = notes;
    this.search = search;
    this.feeds = feeds;
    this.permissions = permissions;
  }

  /**
   * 返回设备当前时间戳。
   * @returns 毫秒时间戳。
   */
  now(): number {
    return Date.now();
  }
}
