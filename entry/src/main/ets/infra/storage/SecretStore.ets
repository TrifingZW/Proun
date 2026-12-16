import { util } from '@kit.ArkTS';
import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';

const ASSET_NOT_FOUND_CODE: number = 24000002;

/**
 * 基于 AssetStoreKit 的密钥存储，用于按配置 ID 安全保存 API Key。
 */
export class SecretStore {
  /**
   * 将 UTF-8 文本编码为字节数组。
   * @param text 原始文本。
   * @returns 字节数组。
   */
  private encode(text: string): Uint8Array {
    return util.TextEncoder.create('utf-8').encodeInto(text);
  }

  /**
   * 将 UTF-8 字节数组解码为文本。
   * @param bytes 字节数组。
   * @returns 文本。
   */
  private decode(bytes: Uint8Array): string {
    return util.TextDecoder.create('utf-8').decodeToString(bytes);
  }

  /**
   * 构造按别名查询的资产条件。
   * @param configId 配置 ID。
   * @param withPlaintext 是否请求返回明文。
   * @returns 查询条件。
   */
  private buildQuery(configId: string, withPlaintext: boolean): asset.AssetMap {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, this.encode(configId));
    if (withPlaintext) {
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    }
    return query;
  }

  /**
   * 保存或更新配置的 API Key。
   * @param configId 配置 ID。
   * @param apiKey API Key 明文。
   */
  async save(configId: string, apiKey: string): Promise<void> {
    const query = this.buildQuery(configId, false);
    let exists = false;
    try {
      const found = await asset.query(this.buildQuery(configId, true));
      exists = found.length > 0;
    } catch (err) {
      const businessError = err as BusinessError;
      if (businessError.code !== ASSET_NOT_FOUND_CODE) {
        throw new Error(`读取已有密钥失败：${businessError.message}`);
      }
    }
    if (exists) {
      const updateAttrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      updateAttrs.set(asset.Tag.SECRET, this.encode(apiKey));
      try {
        await asset.update(query, updateAttrs);
      } catch (err) {
        throw new Error(`更新密钥失败：${(err as BusinessError).message}`);
      }
      return;
    }
    const addAttrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    addAttrs.set(asset.Tag.ALIAS, this.encode(configId));
    addAttrs.set(asset.Tag.SECRET, this.encode(apiKey));
    addAttrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    try {
      await asset.add(addAttrs);
    } catch (err) {
      throw new Error(`保存密钥失败：${(err as BusinessError).message}`);
    }
  }

  /**
   * 读取配置的 API Key。
   * @param configId 配置 ID。
   * @returns API Key，未设置时返回空字符串。
   */
  async getKey(configId: string): Promise<string> {
    try {
      const found = await asset.query(this.buildQuery(configId, true));
      if (found.length === 0) {
        return '';
      }
      const secretValue = found[0].get(asset.Tag.SECRET);
      if (secretValue instanceof Uint8Array) {
        return this.decode(secretValue);
      }
      return '';
    } catch (err) {
      const businessError = err as BusinessError;
      if (businessError.code === ASSET_NOT_FOUND_CODE) {
        return '';
      }
      throw new Error(`读取密钥失败：${businessError.message}`);
    }
  }

  /**
   * 删除配置的 API Key，不存在时忽略。
   * @param configId 配置 ID。
   */
  async deleteKey(configId: string): Promise<void> {
    const query = this.buildQuery(configId, false);
    try {
      await asset.remove(query);
    } catch (err) {
      const businessError = err as BusinessError;
      if (businessError.code !== ASSET_NOT_FOUND_CODE) {
        throw new Error(`删除密钥失败：${businessError.message}`);
      }
    }
  }
}
