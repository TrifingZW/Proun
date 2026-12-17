import { common, Want } from '@kit.AbilityKit';
import { batteryInfo, deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { statfs } from '@kit.CoreFileKit';
import { connection } from '@kit.NetworkKit';
import { notificationManager } from '@kit.NotificationKit';
import { vibrator } from '@kit.SensorServiceKit';
import { window } from '@kit.ArkUI';
import { errorMessage } from '../../common/CancelToken';
import { DeviceGateway, DeviceStatusSnapshot } from '../../domain/tools/DeviceGateway';

/**
 * 鸿蒙设备与系统能力实现。
 */
export class HarmonyDeviceGateway implements DeviceGateway {
  private context: common.Context;

  constructor(context: common.Context) {
    this.context = context;
  }

  private readNetworkSummary(): string {
    try {
      const handle = connection.getDefaultNetSync();
      if (handle.netId === 0) {
        return '未连接';
      }
      const caps = connection.getNetCapabilitiesSync(handle);
      const names: string[] = [];
      for (let i = 0; i < caps.bearerTypes.length; i++) {
        const bearer = caps.bearerTypes[i];
        if (bearer === connection.NetBearType.BEARER_WIFI) {
          names.push('WLAN');
        } else if (bearer === connection.NetBearType.BEARER_CELLULAR) {
          names.push('移动网络');
        } else if (bearer === connection.NetBearType.BEARER_ETHERNET) {
          names.push('以太网');
        } else if (bearer === connection.NetBearType.BEARER_BLUETOOTH) {
          names.push('蓝牙');
        } else if (bearer === connection.NetBearType.BEARER_VPN) {
          names.push('VPN');
        }
      }
      let internet = false;
      const netCaps = caps.networkCap;
      if (netCaps !== undefined) {
        for (let i = 0; i < netCaps.length; i++) {
          if (netCaps[i] === connection.NetCap.NET_CAPABILITY_INTERNET) {
            internet = true;
            break;
          }
        }
      }
      const typeText = names.length > 0 ? names.join('/') : '未知网络';
      return internet ? `已连接（${typeText}，可访问互联网）` : `已连接（${typeText}）`;
    } catch (err) {
      return '未知';
    }
  }

  async getStatusSnapshot(): Promise<DeviceStatusSnapshot> {
    let batteryLevel = 0;
    let charging = false;
    let chargingLabel = '未知';
    try {
      batteryLevel = batteryInfo.batterySOC;
      const state = batteryInfo.chargingStatus;
      if (state === batteryInfo.BatteryChargeState.ENABLE) {
        charging = true;
        chargingLabel = '充电中';
      } else if (state === batteryInfo.BatteryChargeState.FULL) {
        charging = true;
        chargingLabel = '已充满';
      } else if (state === batteryInfo.BatteryChargeState.DISABLE) {
        chargingLabel = '未充电';
      }
    } catch (err) {
    }
    let storageFree = 0;
    let storageTotal = 0;
    try {
      storageFree = await statfs.getFreeSize(this.context.filesDir);
      storageTotal = await statfs.getTotalSize(this.context.filesDir);
    } catch (err) {
    }
    let brand = '';
    let model = '';
    let osVersion = '';
    let sdkApiVersion = 0;
    try {
      brand = deviceInfo.brand;
      model = deviceInfo.productModel;
      osVersion = deviceInfo.osFullName;
      sdkApiVersion = deviceInfo.sdkApiVersion;
    } catch (err) {
    }
    return new DeviceStatusSnapshot(batteryLevel, charging, chargingLabel, this.readNetworkSummary(),
      brand, model, osVersion, sdkApiVersion, storageFree, storageTotal);
  }

  async vibrate(durationMs: number): Promise<void> {
    let bounded = durationMs;
    if (bounded < 10) {
      bounded = 10;
    }
    if (bounded > 1000) {
      bounded = 1000;
    }
    const effect: vibrator.VibrateEffect = {
      type: 'time',
      duration: bounded
    };
    const attribute: vibrator.VibrateAttribute = {
      usage: 'notification'
    };
    try {
      await vibrator.startVibration(effect, attribute);
    } catch (err) {
      throw new Error(`振动失败：${errorMessage(err as Object)}`);
    }
  }

  async setKeepScreenOn(enabled: boolean): Promise<void> {
    try {
      const win = await window.getLastWindow(this.context as common.UIAbilityContext);
      await win.setWindowKeepScreenOn(enabled);
    } catch (err) {
      throw new Error(`设置屏幕常亮失败：${errorMessage(err as Object)}`);
    }
  }

  async copyText(text: string): Promise<void> {
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await board.setData(data);
    } catch (err) {
      throw new Error(`写入剪贴板失败：${errorMessage(err as Object)}`);
    }
  }

  async readText(): Promise<string> {
    // 第三方应用读取非自身写入的剪贴板可能被系统拒绝，失败时由调用方转为可读错误
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = await board.getData();
      return data.getPrimaryText();
    } catch (err) {
      throw new Error(`读取剪贴板失败（系统可能限制读取）：${errorMessage(err as Object)}`);
    }
  }

  async sendNotification(title: string, text: string): Promise<number> {
    let enabled = false;
    try {
      enabled = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        try {
          await notificationManager.requestEnableNotification(this.context as common.UIAbilityContext);
          enabled = await notificationManager.isNotificationEnabled();
        } catch (err) {
        }
      }
    } catch (err) {
      return -1;
    }
    if (!enabled) {
      return -1;
    }
    try {
      const content: notificationManager.NotificationContent = {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: text
        }
      };
      let notificationId = Date.now() % 2147483647;
      if (notificationId <= 0) {
        notificationId = 1;
      }
      const request: notificationManager.NotificationRequest = {
        id: notificationId,
        content: content
      };
      await notificationManager.publish(request);
      return notificationId;
    } catch (err) {
      throw new Error(`发送通知失败：${errorMessage(err as Object)}`);
    }
  }

  async cancelNotification(notificationId: number): Promise<void> {
    try {
      await notificationManager.cancel(notificationId);
    } catch (err) {
      throw new Error(`取消通知失败：${errorMessage(err as Object)}`);
    }
  }

  async openUrl(url: string): Promise<void> {
    try {
      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: url
      };
      await (this.context as common.UIAbilityContext).startAbility(want);
    } catch (err) {
      throw new Error(`打开链接失败：${errorMessage(err as Object)}`);
    }
  }
}
