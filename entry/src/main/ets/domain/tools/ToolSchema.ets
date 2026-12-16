import { asRecord, readField, readNumber, readRecord, readString, readStringArray } from '../../common/JsonUtil';

/**
 * 构造基础参数 schema。
 * @param type JSON Schema 类型。
 * @param description 参数说明。
 * @returns 参数 schema 对象。
 */
export function propSchema(type: string, description: string): Record<string, Object> {
  const schema: Record<string, Object> = {};
  schema['type'] = type;
  schema['description'] = description;
  return schema;
}

/**
 * 构造带数值范围的参数 schema。
 * @param type JSON Schema 类型。
 * @param description 参数说明。
 * @param minimum 最小值。
 * @param maximum 最大值。
 * @returns 参数 schema 对象。
 */
export function rangePropSchema(type: string, description: string, minimum: number,
  maximum: number): Record<string, Object> {
  const schema = propSchema(type, description);
  schema['minimum'] = minimum;
  schema['maximum'] = maximum;
  return schema;
}

/**
 * 构造枚举字符串参数 schema。
 * @param description 参数说明。
 * @param values 允许取值。
 * @returns 参数 schema 对象。
 */
export function enumPropSchema(description: string, values: string[]): Record<string, Object> {
  const schema = propSchema('string', description);
  schema['enum'] = values;
  return schema;
}

/**
 * 构造对象根 schema。
 * @param properties 属性映射。
 * @param required 必填字段名。
 * @returns 对象 schema。
 */
export function objectSchema(properties: Record<string, Object>, required: string[]): Record<string, Object> {
  const schema: Record<string, Object> = {};
  schema['type'] = 'object';
  schema['properties'] = properties;
  schema['required'] = required;
  return schema;
}

/**
 * 按 JSON Schema 子集校验工具参数。
 * @param parameters 工具的 parameters schema。
 * @param args 模型生成的实参。
 * @returns 校验失败原因，空字符串表示通过。
 */
export function validateToolArguments(parameters: Record<string, Object>, args: Record<string, Object>): string {
  const properties = readRecord(parameters, 'properties');
  if (properties === null) {
    return '';
  }
  const required = readStringArray(parameters, 'required');
  for (let i = 0; i < required.length; i++) {
    if (readField(args, required[i]) === null) {
      return `缺少必填参数：${required[i]}`;
    }
  }
  const keys = Object.keys(properties);
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i];
    const prop = readRecord(properties, key);
    const value = readField(args, key);
    if (prop === null || value === null) {
      continue;
    }
    const type = readString(prop, 'type', 'string');
    if (type === 'string' && typeof value !== 'string') {
      return `参数 ${key} 应为字符串`;
    }
    if (type === 'boolean' && typeof value !== 'boolean') {
      return `参数 ${key} 应为布尔值`;
    }
    if (type === 'integer' && (typeof value !== 'number' || !Number.isInteger(value))) {
      return `参数 ${key} 应为整数`;
    }
    if (type === 'number' && (typeof value !== 'number' || Number.isNaN(value))) {
      return `参数 ${key} 应为数字`;
    }
    if (type === 'array' && !Array.isArray(value)) {
      return `参数 ${key} 应为数组`;
    }
    if (type === 'object' && asRecord(value) === null) {
      return `参数 ${key} 应为对象`;
    }
    if (typeof value === 'number') {
      if (readField(prop, 'minimum') !== null) {
        const minimum = readNumber(prop, 'minimum');
        if (value < minimum) {
          return `参数 ${key} 不能小于 ${minimum}`;
        }
      }
      if (readField(prop, 'maximum') !== null) {
        const maximum = readNumber(prop, 'maximum');
        if (value > maximum) {
          return `参数 ${key} 不能大于 ${maximum}`;
        }
      }
    }
    const enumValue = readField(prop, 'enum');
    if (Array.isArray(enumValue)) {
      const allowed = enumValue as Object[];
      let matched = false;
      for (let j = 0; j < allowed.length; j++) {
        if (allowed[j] === value) {
          matched = true;
          break;
        }
      }
      if (!matched) {
        return `参数 ${key} 的取值不在允许范围内`;
      }
    }
  }
  return '';
}

/**
 * 解析模型生成的工具参数 JSON。
 * @param argumentsJson 模型输出的参数字符串。
 * @returns 参数对象，空字符串按空对象处理。
 */
export function parseToolArgumentsJson(argumentsJson: string): Record<string, Object> {
  const text = argumentsJson.trim();
  if (text.length === 0) {
    return {};
  }
  const parsed: Object = JSON.parse(text) as Object;
  const record = asRecord(parsed);
  if (record === null) {
    throw new Error('工具参数必须是 JSON 对象');
  }
  return record;
}
