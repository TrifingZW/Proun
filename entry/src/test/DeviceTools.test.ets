import { describe, expect, it } from '@ohos/hypium';
import { DeviceGateway, DeviceStatusSnapshot } from '../main/ets/domain/tools/DeviceGateway';
import {
  CancelLocalNotificationTool,
  CopyToClipboardTool,
  GetBatteryStatusTool,
  GetDeviceStatusTool,
  GetNetworkStatusTool,
  OpenUrlTool,
  ReadClipboardTool,
  SendLocalNotificationTool,
  SetKeepScreenOnTool,
  VibrateTool
} from '../main/ets/domain/tools/DeviceTools';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';
import { TestToolContext } from './ToolTestDoubles';

class FakeDeviceGateway implements DeviceGateway {
  clipboardText: string = '';
  vibratedDurations: number[] = [];
  keepScreenOnValues: boolean[] = [];
  notifications: string[] = [];
  cancelledNotifications: number[] = [];
  openedUrls: string[] = [];
  notificationAllowed: boolean = true;
  shouldThrow: boolean = false;

  private maybeThrow(): void {
    if (this.shouldThrow) {
      throw new Error('device failed');
    }
  }

  async getStatusSnapshot(): Promise<DeviceStatusSnapshot> {
    this.maybeThrow();
    return new DeviceStatusSnapshot(72, true, '充电中', '已连接（WLAN，可访问互联网）',
      'HUAWEI', 'Mate 60', 'HarmonyOS 6.0', 26, 50 * 1024 * 1024 * 1024, 256 * 1024 * 1024 * 1024);
  }

  async vibrate(durationMs: number): Promise<void> {
    this.maybeThrow();
    this.vibratedDurations.push(durationMs);
  }

  async setKeepScreenOn(enabled: boolean): Promise<void> {
    this.maybeThrow();
    this.keepScreenOnValues.push(enabled);
  }

  async copyText(text: string): Promise<void> {
    this.maybeThrow();
    this.clipboardText = text;
  }

  async readText(): Promise<string> {
    this.maybeThrow();
    return this.clipboardText;
  }

  async sendNotification(title: string, text: string): Promise<number> {
    this.maybeThrow();
    if (!this.notificationAllowed) {
      return -1;
    }
    this.notifications.push(`${title}:${text}`);
    return 100;
  }

  async cancelNotification(notificationId: number): Promise<void> {
    this.maybeThrow();
    this.cancelledNotifications.push(notificationId);
  }

  async openUrl(url: string): Promise<void> {
    this.maybeThrow();
    this.openedUrls.push(url);
  }
}

export default function deviceToolsTest() {
  describe('DeviceTools', () => {
    it('reportsDeviceBatteryNetworkAndStatus', 0, async () => {
      const gateway = new FakeDeviceGateway();
      const context = new TestToolContext();
      context.device = gateway;
      const status = await new GetDeviceStatusTool().execute({}, context);
      expect(status.ok).assertTrue();
      expect(status.content.indexOf('72%') >= 0).assertTrue();
      expect(status.content.indexOf('已连接') >= 0).assertTrue();
      expect(status.content.indexOf('Mate 60') >= 0).assertTrue();
      const battery = await new GetBatteryStatusTool().execute({}, context);
      expect(battery.ok).assertTrue();
      expect(battery.content.indexOf('充电中') >= 0).assertTrue();
      const network = await new GetNetworkStatusTool().execute({}, context);
      expect(network.ok).assertTrue();
      expect(network.content.indexOf('WLAN') >= 0).assertTrue();
      const noGateway = new TestToolContext();
      const missing = await new GetBatteryStatusTool().execute({}, noGateway);
      expect(missing.ok).assertFalse();
      gateway.shouldThrow = true;
      expect((await new GetDeviceStatusTool().execute({}, context)).ok).assertFalse();
      expect((await new GetNetworkStatusTool().execute({}, context)).ok).assertFalse();
    });

    it('handlesVibrateAndKeepScreenOn', 0, async () => {
      const gateway = new FakeDeviceGateway();
      const context = new TestToolContext();
      context.device = gateway;
      const vibrate = new VibrateTool();
      expect((await vibrate.execute({}, context)).ok).assertTrue();
      expect(gateway.vibratedDurations[0]).assertEqual(150);
      expect((await vibrate.execute(parseToolArgumentsJson('{"durationMs":300}'), context)).ok).assertTrue();
      expect(gateway.vibratedDurations[1]).assertEqual(300);
      expect((await vibrate.execute(parseToolArgumentsJson('{"durationMs":5000}'), context)).ok).assertFalse();
      const keepOn = new SetKeepScreenOnTool();
      expect((await keepOn.execute(parseToolArgumentsJson('{"enabled":true}'), context)).ok).assertTrue();
      expect(gateway.keepScreenOnValues[0]).assertTrue();
      expect((await keepOn.execute({}, context)).ok).assertFalse();
    });

    it('handlesClipboardReadAndWrite', 0, async () => {
      const gateway = new FakeDeviceGateway();
      const context = new TestToolContext();
      context.device = gateway;
      const copy = new CopyToClipboardTool();
      expect((await copy.execute(parseToolArgumentsJson('{"text":"hello"}'), context)).ok).assertTrue();
      expect(gateway.clipboardText).assertEqual('hello');
      expect((await copy.execute(parseToolArgumentsJson('{"text":""}'), context)).ok).assertFalse();
      const read = new ReadClipboardTool();
      const readResult = await read.execute({}, context);
      expect(readResult.ok).assertTrue();
      expect(readResult.content.indexOf('hello') >= 0).assertTrue();
      expect(read.requiresConfirmation).assertFalse();
      gateway.clipboardText = '';
      const empty = await read.execute({}, context);
      expect(empty.ok).assertTrue();
      expect(empty.content.indexOf('没有文本') >= 0).assertTrue();
      gateway.shouldThrow = true;
      expect((await read.execute({}, context)).ok).assertFalse();
    });

    it('sendsAndCancelsNotifications', 0, async () => {
      const gateway = new FakeDeviceGateway();
      const context = new TestToolContext();
      context.device = gateway;
      const send = new SendLocalNotificationTool();
      const sent = await send.execute(parseToolArgumentsJson('{"title":"提醒","text":"喝水"}'), context);
      expect(sent.ok).assertTrue();
      expect(sent.content.indexOf('100') >= 0).assertTrue();
      expect(gateway.notifications[0]).assertEqual('提醒:喝水');
      expect((await send.execute(parseToolArgumentsJson('{"title":"","text":"x"}'), context)).ok).assertFalse();
      expect((await send.execute(parseToolArgumentsJson('{"title":"t","text":""}'), context)).ok).assertFalse();
      gateway.notificationAllowed = false;
      expect((await send.execute(parseToolArgumentsJson('{"title":"t","text":"x"}'), context)).ok).assertFalse();
      const cancel = new CancelLocalNotificationTool();
      expect((await cancel.execute(parseToolArgumentsJson('{"notificationId":7}'), context)).ok).assertTrue();
      expect(gateway.cancelledNotifications[0]).assertEqual(7);
      expect((await cancel.execute(parseToolArgumentsJson('{"notificationId":-1}'), context)).ok).assertFalse();
    });

    it('opensOnlyHttpUrls', 0, async () => {
      const gateway = new FakeDeviceGateway();
      const context = new TestToolContext();
      context.device = gateway;
      const openUrl = new OpenUrlTool();
      expect(openUrl.requiresConfirmation).assertFalse();
      expect((await openUrl.execute(parseToolArgumentsJson('{"url":"https://example.com"}'), context)).ok)
        .assertTrue();
      expect(gateway.openedUrls[0]).assertEqual('https://example.com');
      expect((await openUrl.execute(parseToolArgumentsJson('{"url":"file:///etc/passwd"}'), context)).ok)
        .assertFalse();
      expect(gateway.openedUrls.length).assertEqual(1);
    });
  });
}
