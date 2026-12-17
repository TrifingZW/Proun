/**
 * 设备状态快照。
 */
export class DeviceStatusSnapshot {
  batteryLevel: number;
  charging: boolean;
  chargingLabel: string;
  networkSummary: string;
  brand: string;
  model: string;
  osVersion: string;
  sdkApiVersion: number;
  storageFreeBytes: number;
  storageTotalBytes: number;

  constructor(batteryLevel: number = 0, charging: boolean = false, chargingLabel: string = '未知',
    networkSummary: string = '未知', brand: string = '', model: string = '', osVersion: string = '',
    sdkApiVersion: number = 0, storageFreeBytes: number = 0, storageTotalBytes: number = 0) {
    this.batteryLevel = batteryLevel;
    this.charging = charging;
    this.chargingLabel = chargingLabel;
    this.networkSummary = networkSummary;
    this.brand = brand;
    this.model = model;
    this.osVersion = osVersion;
    this.sdkApiVersion = sdkApiVersion;
    this.storageFreeBytes = storageFreeBytes;
    this.storageTotalBytes = storageTotalBytes;
  }
}

/**
 * 设备与系统能力网关：聚合电量、网络、剪贴板、振动、通知与链接打开等平台能力。
 */
export interface DeviceGateway {
  /**
   * 读取设备状态快照。
   * @returns 电量、网络、型号、系统与存储信息。
   */
  getStatusSnapshot(): Promise<DeviceStatusSnapshot>;

  /**
   * 触发一次振动。
   * @param durationMs 振动时长（毫秒）。
   */
  vibrate(durationMs: number): Promise<void>;

  /**
   * 设置当前窗口是否保持屏幕常亮。
   * @param enabled 是否保持常亮。
   */
  setKeepScreenOn(enabled: boolean): Promise<void>;

  /**
   * 写入系统剪贴板。
   * @param text 要写入的文本。
   */
  copyText(text: string): Promise<void>;

  /**
   * 读取系统剪贴板文本。
   * @returns 剪贴板文本，空剪贴板返回空字符串。
   */
  readText(): Promise<string>;

  /**
   * 发送本地通知。
   * @param title 通知标题。
   * @param text 通知正文。
   * @returns 通知 ID；权限未开启返回 -1。
   */
  sendNotification(title: string, text: string): Promise<number>;

  /**
   * 取消指定本地通知。
   * @param notificationId 通知 ID。
   */
  cancelNotification(notificationId: number): Promise<void>;

  /**
   * 打开 http/https 链接。
   * @param url 已校验的链接。
   */
  openUrl(url: string): Promise<void>;
}
