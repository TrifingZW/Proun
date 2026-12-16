import { relationalStore } from '@kit.ArkData';
import { ModelConfig } from '../../domain/models/ModelConfig';
import { Database } from './Database';

/**
 * 模型配置持久化仓储，API Key 不在此保存。
 */
export class ModelConfigRepository {
  private db: Database;

  constructor(db: Database) {
    this.db = db;
  }

  /**
   * 查询全部模型配置，按创建时间升序。
   * @returns 模型配置列表。
   */
  async listConfigs(): Promise<ModelConfig[]> {
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, name, base_url, model, temperature, max_tokens, stream_enabled, created_at ' +
        'FROM model_configs ORDER BY created_at ASC'
    );
    const configs: ModelConfig[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const config = new ModelConfig(
          resultSet.getString(resultSet.getColumnIndex('id')),
          resultSet.getString(resultSet.getColumnIndex('name')),
          resultSet.getString(resultSet.getColumnIndex('base_url')),
          resultSet.getString(resultSet.getColumnIndex('model')),
          resultSet.getDouble(resultSet.getColumnIndex('temperature')),
          resultSet.getLong(resultSet.getColumnIndex('max_tokens')),
          resultSet.getLong(resultSet.getColumnIndex('stream_enabled')) === 1,
          resultSet.getLong(resultSet.getColumnIndex('created_at'))
        );
        configs.push(config);
      }
    } finally {
      resultSet.close();
    }
    return configs;
  }

  /**
   * 新增或覆盖模型配置。
   * @param config 模型配置。
   */
  async saveConfig(config: ModelConfig): Promise<void> {
    const args: relationalStore.ValueType[] = [
      config.id,
      config.name,
      config.baseUrl,
      config.model,
      config.temperature,
      config.maxTokens,
      config.streamEnabled ? 1 : 0,
      config.createdAt
    ];
    await this.db.getStore().executeSql(
      'INSERT OR REPLACE INTO model_configs(id, name, base_url, model, temperature, max_tokens, stream_enabled, ' +
        'created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      args
    );
  }

  /**
   * 删除模型配置。
   * @param configId 配置 ID。
   */
  async deleteConfig(configId: string): Promise<void> {
    const args: relationalStore.ValueType[] = [configId];
    await this.db.getStore().executeSql('DELETE FROM model_configs WHERE id = ?', args);
  }
}
