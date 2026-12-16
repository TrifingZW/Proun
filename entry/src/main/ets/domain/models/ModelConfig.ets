import { newId } from '../../common/Ids';

/**
 * 模型配置，采用 OpenAI 兼容的 Chat Completions 协议。
 * API Key 不保存在该对象中，由 SecretStore 按配置 ID 单独管理。
 */
export class ModelConfig {
  id: string;
  name: string;
  baseUrl: string;
  model: string;
  temperature: number;
  maxTokens: number;
  streamEnabled: boolean;
  createdAt: number;

  constructor(id: string = '', name: string = '', baseUrl: string = 'https://api.openai.com/v1',
    model: string = '', temperature: number = 0.7, maxTokens: number = 2048,
    streamEnabled: boolean = true, createdAt: number = Date.now()) {
    this.id = id.length > 0 ? id : newId('cfg');
    this.name = name;
    this.baseUrl = baseUrl;
    this.model = model;
    this.temperature = temperature;
    this.maxTokens = maxTokens;
    this.streamEnabled = streamEnabled;
    this.createdAt = createdAt;
  }

  /**
   * 复制配置以便修改而不影响原对象。
   * @returns 配置副本。
   */
  clone(): ModelConfig {
    return new ModelConfig(this.id, this.name, this.baseUrl, this.model, this.temperature,
      this.maxTokens, this.streamEnabled, this.createdAt);
  }
}
