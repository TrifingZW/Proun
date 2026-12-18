import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { isHttpUrl } from '../../common/WebUrl';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { DeviceGateway, DeviceStatusSnapshot } from './DeviceGateway';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

function formatBytes(bytes: number): string {
  if (bytes <= 0) {
    return '未知';
  }
  const gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 1) {
    return `${gb.toFixed(2)} GB`;
  }
  const mb = bytes / (1024 * 1024);
  return `${mb.toFixed(1)} MB`;
}

function deviceGateway(context: ToolRunContext): DeviceGateway | null {
  const gateway = context.device;
  return gateway === undefined ? null : gateway;
}

/**
 * 汇总设备状态：电量、网络、设备型号、系统版本与存储空间。
 */
export class GetDeviceStatusTool implements AgentTool {
  readonly name: string = 'get_device_status';
  readonly description: string = '获取手机当前状态：电量与充电状态、网络连接、设备型号、系统版本和可用存储空间。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', true, false,
    ['电量', '电池', '设备状态', '存储空间', '网络状态', '手机状态', '系统版本']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    try {
      const status: DeviceStatusSnapshot = await gateway.getStatusSnapshot();
      return ToolResult.success(`电量：${status.batteryLevel}%（${status.chargingLabel}）\n` +
        `网络：${status.networkSummary}\n` +
        `设备：${status.brand} ${status.model}\n` +
        `系统：${status.osVersion}（API ${status.sdkApiVersion}）\n` +
        `存储：可用 ${formatBytes(status.storageFreeBytes)} / 总计 ${formatBytes(status.storageTotalBytes)}`);
    } catch (err) {
      return ToolResult.failure(`读取设备状态失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 获取电量与充电状态。
 */
export class GetBatteryStatusTool implements AgentTool {
  readonly name: string = 'get_battery_status';
  readonly description: string = '获取当前手机电量和充电状态。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', true, false,
    ['电量', '电池', '多少电', '还有电', '没电', '还剩多少电', '充电']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    try {
      const status = await gateway.getStatusSnapshot();
      return ToolResult.success(`当前电量：${status.batteryLevel}%，状态：${status.chargingLabel}`);
    } catch (err) {
      return ToolResult.failure(`读取电量失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 获取网络连接状态。
 */
export class GetNetworkStatusTool implements AgentTool {
  readonly name: string = 'get_network_status';
  readonly description: string = '获取当前手机网络连接类型与是否可访问互联网。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', true, false, ['网络', 'wifi', 'wlan', '流量', '联网', '有没有网']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    try {
      const status = await gateway.getStatusSnapshot();
      return ToolResult.success(`网络状态：${status.networkSummary}`);
    } catch (err) {
      return ToolResult.failure(`读取网络状态失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 触发设备振动。
 */
export class VibrateTool implements AgentTool {
  readonly name: string = 'vibrate';
  readonly description: string = '让手机振动一下，可指定 10 到 1000 毫秒的时长，默认 150 毫秒。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', false, false, ['震动', '振动', '振一下', 'vibrate']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['durationMs'] = propSchema('integer', '可选，振动时长（毫秒），范围 10 到 1000，默认 150。');
    this.parameters = objectSchema(props, []);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    let duration = 150;
    const value = readField(args, 'durationMs');
    if (value !== null) {
      if (typeof value !== 'number' || !Number.isInteger(value) || value < 10 || value > 1000) {
        return ToolResult.failure('durationMs 必须是 10 到 1000 的整数');
      }
      duration = value;
    }
    try {
      await gateway.vibrate(duration);
      return ToolResult.success(`已振动 ${duration} 毫秒。`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 设置屏幕保持常亮。
 */
export class SetKeepScreenOnTool implements AgentTool {
  readonly name: string = 'set_keep_screen_on';
  readonly description: string = '设置当前 Proun 页面是否保持屏幕常亮。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', false, true,
    ['屏幕常亮', '不要熄屏', '保持亮屏', 'keep screen on']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['enabled'] = propSchema('boolean', 'true 表示保持屏幕常亮，false 表示取消。');
    this.parameters = objectSchema(props, ['enabled']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    const enabledValue = readField(args, 'enabled');
    if (typeof enabledValue !== 'boolean') {
      return ToolResult.failure('参数 enabled 必须是布尔值');
    }
    try {
      await gateway.setKeepScreenOn(enabledValue);
      return ToolResult.success(enabledValue ? '已开启屏幕常亮。' : '已取消屏幕常亮。');
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 写入系统剪贴板。
 */
export class CopyToClipboardTool implements AgentTool {
  readonly name: string = 'copy_to_clipboard';
  readonly description: string = '把指定文本复制到系统剪贴板。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', false, false, ['复制', '剪贴板', 'copy', 'clipboard']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['text'] = propSchema('string', '要复制的文本。');
    this.parameters = objectSchema(props, ['text']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    const text = readString(args, 'text', '');
    if (text.length === 0) {
      return ToolResult.failure('缺少要复制的文本');
    }
    if (text.length > 10000) {
      return ToolResult.failure('文本过长，最多 10000 字符');
    }
    try {
      await gateway.copyText(text);
      return ToolResult.success(`已复制 ${text.length} 个字符到剪贴板。`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 读取系统剪贴板文本。
 */
export class ReadClipboardTool implements AgentTool {
  readonly name: string = 'read_clipboard';
  readonly description: string = '读取系统剪贴板中的文本内容。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('device', 'device', false, true, ['剪贴板', '粘贴', 'clipboard', 'paste']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    try {
      const text = await gateway.readText();
      if (text.length === 0) {
        return ToolResult.success('剪贴板中没有文本内容。');
      }
      const output = text.length > 4000 ? `${text.substring(0, 4000)}…` : text;
      return ToolResult.success(`剪贴板内容：\n${output}`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 发送本地通知。
 */
export class SendLocalNotificationTool implements AgentTool {
  readonly name: string = 'send_local_notification';
  readonly description: string = '发送一条本地系统通知，需要用户已允许通知权限。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notification', 'device', false, true,
    ['通知', '发通知', '通知栏', 'notification']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['title'] = propSchema('string', '通知标题，最多 100 字符。');
    props['text'] = propSchema('string', '通知正文，最多 500 字符。');
    this.parameters = objectSchema(props, ['title', 'text']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    const title = readString(args, 'title', '').trim();
    const text = readString(args, 'text', '').trim();
    if (title.length === 0) {
      return ToolResult.failure('缺少通知标题');
    }
    if (text.length === 0) {
      return ToolResult.failure('缺少通知正文');
    }
    if (title.length > 100) {
      return ToolResult.failure('通知标题过长，最多 100 字符');
    }
    if (text.length > 500) {
      return ToolResult.failure('通知正文过长，最多 500 字符');
    }
    try {
      const notificationId = await gateway.sendNotification(title, text);
      if (notificationId < 0) {
        return ToolResult.failure('通知权限未开启，请在系统设置中允许 Proun 发送通知后重试');
      }
      return ToolResult.success(`已发送本地通知（ID：${notificationId}），可用 cancel_local_notification 取消。`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 取消本地通知。
 */
export class CancelLocalNotificationTool implements AgentTool {
  readonly name: string = 'cancel_local_notification';
  readonly description: string = '取消指定 ID 的本地通知。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notification', 'device', false, false, ['取消通知', '移除通知']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['notificationId'] = propSchema('integer', '通知 ID。');
    this.parameters = objectSchema(props, ['notificationId']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    const idValue = readField(args, 'notificationId');
    if (typeof idValue !== 'number' || !Number.isInteger(idValue) || idValue < 0) {
      return ToolResult.failure('notificationId 必须是非负整数');
    }
    try {
      await gateway.cancelNotification(idValue);
      return ToolResult.success(`已取消通知 ${idValue}。`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}

/**
 * 在系统浏览器或应用中打开链接。
 */
export class OpenUrlTool implements AgentTool {
  readonly name: string = 'open_url';
  readonly description: string = '使用系统浏览器或其他应用打开一个 http/https 链接。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('apps', 'device', false, true,
    ['打开', '打开网页', '打开链接', '打开网址', '浏览器', 'open url', 'open link']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['url'] = propSchema('string', '要打开的 http 或 https 链接。');
    this.parameters = objectSchema(props, ['url']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const gateway = deviceGateway(context);
    if (gateway === null) {
      return ToolResult.failure('设备能力不可用');
    }
    const url = readString(args, 'url', '').trim();
    if (!isHttpUrl(url)) {
      return ToolResult.failure('请提供合法的 http 或 https 链接');
    }
    try {
      await gateway.openUrl(url);
      return ToolResult.success(`已请求打开链接：${url}`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}
