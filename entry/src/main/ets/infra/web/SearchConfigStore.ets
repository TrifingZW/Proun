import { AppPreferences } from '../storage/AppPreferences';
import { SecretStore } from '../storage/SecretStore';

const KEY_SEARCH_PROVIDER: string = 'search_provider';
const SEARCH_SECRET_ID: string = 'proun_search_provider';

export const SEARCH_PROVIDER_TAVILY: string = 'tavily';
export const SEARCH_PROVIDER_BRAVE: string = 'brave';

/**
 * 搜索服务配置存储：提供者保存在 Preferences，API Key 保存在 AssetStoreKit。
 */
export class SearchConfigStore {
  private prefs: AppPreferences;
  private secrets: SecretStore;

  constructor(prefs: AppPreferences, secrets: SecretStore) {
    this.prefs = prefs;
    this.secrets = secrets;
  }

  /**
   * 当前搜索提供者。
   * @returns 提供者标识，未配置返回空字符串。
   */
  async getProvider(): Promise<string> {
    const provider = await this.prefs.getString(KEY_SEARCH_PROVIDER, '');
    if (provider === SEARCH_PROVIDER_TAVILY || provider === SEARCH_PROVIDER_BRAVE) {
      return provider;
    }
    return '';
  }

  /**
   * 保存搜索提供者。
   * @param provider 提供者标识，空字符串表示停用。
   */
  async setProvider(provider: string): Promise<void> {
    if (provider.length > 0 && provider !== SEARCH_PROVIDER_TAVILY && provider !== SEARCH_PROVIDER_BRAVE) {
      throw new Error('不支持的搜索服务');
    }
    await this.prefs.setString(KEY_SEARCH_PROVIDER, provider);
  }

  /**
   * 读取搜索 API Key。
   * @returns API Key，未配置返回空字符串。
   */
  async getApiKey(): Promise<string> {
    return this.secrets.getKey(SEARCH_SECRET_ID);
  }

  /**
   * 保存搜索 API Key，空值忽略。
   * @param apiKey API Key。
   */
  async saveApiKey(apiKey: string): Promise<void> {
    const trimmed = apiKey.trim();
    if (trimmed.length > 0) {
      await this.secrets.save(SEARCH_SECRET_ID, trimmed);
    }
  }

  /**
   * 搜索服务是否已配置完整。
   * @returns 存在提供者与 API Key 时返回 true。
   */
  async isConfigured(): Promise<boolean> {
    const provider = await this.getProvider();
    if (provider.length === 0) {
      return false;
    }
    const key = await this.getApiKey();
    return key.length > 0;
  }
}
