import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'proun_prefs';

/**
 * 轻量键值存储，用于记录当前会话与当前模型配置 ID。
 */
export class AppPreferences {
  private prefs: preferences.Preferences;

  private constructor(prefs: preferences.Preferences) {
    this.prefs = prefs;
  }

  /**
   * 打开偏好存储。
   * @param context 应用上下文。
   * @returns 偏好存储实例。
   */
  static async open(context: common.UIAbilityContext): Promise<AppPreferences> {
    const options: preferences.Options = { name: PREFERENCES_NAME };
    const prefs = await preferences.getPreferences(context, options);
    return new AppPreferences(prefs);
  }

  /**
   * 读取字符串值。
   * @param key 键名。
   * @param fallback 缺省值。
   * @returns 字符串值。
   */
  async getString(key: string, fallback: string = ''): Promise<string> {
    const value = await this.prefs.get(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  /**
   * 写入并持久化字符串值。
   * @param key 键名。
   * @param value 值。
   */
  async setString(key: string, value: string): Promise<void> {
    await this.prefs.put(key, value);
    await this.prefs.flush();
  }
}
