import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { describeLocalNow, formatDateTime } from '../../common/TimeFormat';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

/**
 * 简单算术表达式解析器，仅支持数字、括号与四则/取模/乘方，不使用动态求值。
 */
class ArithmeticParser {
  private text: string;
  private pos: number = 0;

  constructor(text: string) {
    this.text = text;
  }

  parse(): number {
    const value = this.parseExpression();
    this.skipSpaces();
    if (this.pos < this.text.length) {
      throw new Error(`无法识别的字符：${this.text.charAt(this.pos)}`);
    }
    if (!Number.isFinite(value)) {
      throw new Error('计算结果不是有限数值');
    }
    return value;
  }

  private skipSpaces(): void {
    while (this.pos < this.text.length && this.text.charAt(this.pos).trim().length === 0) {
      this.pos++;
    }
  }

  private peek(): string {
    return this.pos < this.text.length ? this.text.charAt(this.pos) : '';
  }

  private parseExpression(): number {
    let value = this.parseTerm();
    while (true) {
      this.skipSpaces();
      const ch = this.peek();
      if (ch === '+') {
        this.pos++;
        value += this.parseTerm();
      } else if (ch === '-') {
        this.pos++;
        value -= this.parseTerm();
      } else {
        break;
      }
    }
    return value;
  }

  private parseTerm(): number {
    let value = this.parsePower();
    while (true) {
      this.skipSpaces();
      const ch = this.peek();
      if (ch === '*') {
        this.pos++;
        value *= this.parsePower();
      } else if (ch === '/') {
        this.pos++;
        const right = this.parsePower();
        if (right === 0) {
          throw new Error('除数不能为 0');
        }
        value /= right;
      } else if (ch === '%') {
        this.pos++;
        const right = this.parsePower();
        if (right === 0) {
          throw new Error('除数不能为 0');
        }
        value %= right;
      } else {
        break;
      }
    }
    return value;
  }

  private parsePower(): number {
    const base = this.parseUnary();
    this.skipSpaces();
    if (this.peek() === '^') {
      this.pos++;
      const exponent = this.parsePower();
      return Math.pow(base, exponent);
    }
    return base;
  }

  private parseUnary(): number {
    this.skipSpaces();
    const ch = this.peek();
    if (ch === '+') {
      this.pos++;
      return this.parseUnary();
    }
    if (ch === '-') {
      this.pos++;
      return -this.parseUnary();
    }
    return this.parsePrimary();
  }

  private parsePrimary(): number {
    this.skipSpaces();
    if (this.peek() === '(') {
      this.pos++;
      const value = this.parseExpression();
      this.skipSpaces();
      if (this.peek() !== ')') {
        throw new Error('缺少右括号');
      }
      this.pos++;
      return value;
    }
    const start = this.pos;
    let dotCount = 0;
    while (this.pos < this.text.length) {
      const ch = this.text.charAt(this.pos);
      if (ch >= '0' && ch <= '9') {
        this.pos++;
      } else if (ch === '.' && dotCount === 0) {
        dotCount++;
        this.pos++;
      } else {
        break;
      }
    }
    if (this.pos === start) {
      throw new Error('表达式格式错误');
    }
    const value = Number(this.text.substring(start, this.pos));
    if (Number.isNaN(value)) {
      throw new Error('数字格式错误');
    }
    return value;
  }
}

/**
 * 计算算术表达式。
 * @param expression 表达式。
 * @returns 计算结果。
 */
export function evaluateArithmetic(expression: string): number {
  const normalized = expression.replace(/×/g, '*').replace(/÷/g, '/').trim();
  if (normalized.length === 0) {
    throw new Error('表达式不能为空');
  }
  if (normalized.length > 200) {
    throw new Error('表达式过长');
  }
  return new ArithmeticParser(normalized).parse();
}

class UnitDef {
  category: string;
  factor: number;

  constructor(category: string, factor: number) {
    this.category = category;
    this.factor = factor;
  }
}

function findUnit(raw: string): UnitDef | null {
  const unit = raw.trim().toLowerCase();
  if (unit === 'm' || unit === 'meter' || unit === '米') {
    return new UnitDef('length', 1);
  }
  if (unit === 'km' || unit === '千米' || unit === '公里') {
    return new UnitDef('length', 1000);
  }
  if (unit === 'cm' || unit === '厘米') {
    return new UnitDef('length', 0.01);
  }
  if (unit === 'mm' || unit === '毫米') {
    return new UnitDef('length', 0.001);
  }
  if (unit === 'mi' || unit === 'mile' || unit === '英里') {
    return new UnitDef('length', 1609.344);
  }
  if (unit === 'yd' || unit === 'yard' || unit === '码') {
    return new UnitDef('length', 0.9144);
  }
  if (unit === 'ft' || unit === 'foot' || unit === '英尺') {
    return new UnitDef('length', 0.3048);
  }
  if (unit === 'in' || unit === 'inch' || unit === '英寸') {
    return new UnitDef('length', 0.0254);
  }
  if (unit === 'kg' || unit === '千克' || unit === '公斤') {
    return new UnitDef('mass', 1);
  }
  if (unit === 'g' || unit === '克') {
    return new UnitDef('mass', 0.001);
  }
  if (unit === 'mg' || unit === '毫克') {
    return new UnitDef('mass', 0.000001);
  }
  if (unit === 'lb' || unit === '磅') {
    return new UnitDef('mass', 0.45359237);
  }
  if (unit === 'oz' || unit === '盎司') {
    return new UnitDef('mass', 0.028349523125);
  }
  if (unit === 't' || unit === 'ton' || unit === '吨') {
    return new UnitDef('mass', 1000);
  }
  if (unit === 'b' || unit === 'byte' || unit === '字节') {
    return new UnitDef('data', 1);
  }
  if (unit === 'kb' || unit === '千字节') {
    return new UnitDef('data', 1024);
  }
  if (unit === 'mb' || unit === '兆字节') {
    return new UnitDef('data', 1024 * 1024);
  }
  if (unit === 'gb' || unit === '吉字节') {
    return new UnitDef('data', 1024 * 1024 * 1024);
  }
  if (unit === 'tb') {
    return new UnitDef('data', 1024 * 1024 * 1024 * 1024);
  }
  if (unit === 's' || unit === 'sec' || unit === '秒') {
    return new UnitDef('time', 1);
  }
  if (unit === 'min' || unit === 'minute' || unit === '分钟') {
    return new UnitDef('time', 60);
  }
  if (unit === 'h' || unit === 'hour' || unit === '小时') {
    return new UnitDef('time', 3600);
  }
  if (unit === 'd' || unit === 'day' || unit === '天') {
    return new UnitDef('time', 86400);
  }
  if (unit === 'week' || unit === '周' || unit === '星期') {
    return new UnitDef('time', 604800);
  }
  if (unit === 'l' || unit === 'liter' || unit === '升') {
    return new UnitDef('volume', 1);
  }
  if (unit === 'ml' || unit === '毫升') {
    return new UnitDef('volume', 0.001);
  }
  const temp = findTemperatureUnit(unit);
  if (temp.length > 0) {
    return new UnitDef('temperature', 1);
  }
  return null;
}

function findTemperatureUnit(unit: string): string {
  if (unit === 'c' || unit === '°c' || unit === 'celsius' || unit === '摄氏度' || unit === '摄氏') {
    return 'c';
  }
  if (unit === 'f' || unit === '°f' || unit === 'fahrenheit' || unit === '华氏度' || unit === '华氏') {
    return 'f';
  }
  if (unit === 'k' || unit === 'kelvin' || unit === '开尔文') {
    return 'k';
  }
  return '';
}

/**
 * 单位换算。
 * @param value 数值。
 * @param fromRaw 源单位。
 * @param toRaw 目标单位。
 * @returns 换算结果。
 */
export function convertUnitsValue(value: number, fromRaw: string, toRaw: string): number {
  const fromTemp = findTemperatureUnit(fromRaw.trim().toLowerCase());
  const toTemp = findTemperatureUnit(toRaw.trim().toLowerCase());
  if (fromTemp.length > 0 && toTemp.length > 0) {
    let celsius = value;
    if (fromTemp === 'f') {
      celsius = (value - 32) * 5 / 9;
    } else if (fromTemp === 'k') {
      celsius = value - 273.15;
    }
    if (toTemp === 'f') {
      return celsius * 9 / 5 + 32;
    }
    if (toTemp === 'k') {
      return celsius + 273.15;
    }
    return celsius;
  }
  const from = findUnit(fromRaw);
  const to = findUnit(toRaw);
  if (from === null || to === null) {
    throw new Error('不支持的单位，请使用常见单位（m/km/cm/mm、kg/g/lb、B/KB/MB/GB、s/min/h/day、C/F/K 等）');
  }
  if (from.category !== to.category) {
    throw new Error('源单位与目标单位类型不一致');
  }
  return value * from.factor / to.factor;
}

/**
 * 格式化数字，去除多余尾随零。
 * @param value 数值。
 * @returns 文本。
 */
export function formatNumber(value: number): string {
  if (!Number.isFinite(value)) {
    return 'NaN';
  }
  if (Number.isInteger(value)) {
    return `${value}`;
  }
  if (Math.abs(value) >= 1e12 || (Math.abs(value) > 0 && Math.abs(value) < 1e-6)) {
    return value.toExponential(6);
  }
  const fixed = value.toFixed(6);
  return fixed.replace(/0+$/, '').replace(/\.$/, '');
}

/**
 * 获取当前本地时间与时间戳。
 */
export class GetCurrentTimeTool implements AgentTool {
  readonly name: string = 'get_current_time';
  readonly description: string = '获取当前设备本地时间、星期、时区与毫秒时间戳。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('time', 'time', true, false,
    ['现在几点', '当前时间', '今天日期', '星期几', '几号', '时间戳']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const now = new Date(context.now());
    return ToolResult.success(`当前本地时间：${describeLocalNow(now)}\n时间戳（毫秒）：${now.getTime()}`);
  }
}

/**
 * 在指定时间基础上增加天数、小时或分钟。
 */
export class CalculateDatetimeTool implements AgentTool {
  readonly name: string = 'calculate_datetime';
  readonly description: string = '基于当前时间或给定毫秒时间戳，加减天数、小时或分钟，返回本地时间与时间戳。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('time', 'time', true, false,
    ['日期计算', '时间计算', '几天后', '小时后', '分钟后', '时间戳']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['baseTimestampMs'] = propSchema('integer', '可选的基准毫秒时间戳，不传则使用当前时间。');
    props['addDays'] = propSchema('integer', '可选，增加的天数，可为负数。');
    props['addHours'] = propSchema('integer', '可选，增加的小时数，可为负数。');
    props['addMinutes'] = propSchema('integer', '可选，增加的分钟数，可为负数。');
    this.parameters = objectSchema(props, []);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const baseValue = readField(args, 'baseTimestampMs');
    let base = context.now();
    if (baseValue !== null) {
      if (typeof baseValue !== 'number' || !Number.isInteger(baseValue) || baseValue < 0) {
        return ToolResult.failure('baseTimestampMs 必须是非负整数');
      }
      base = baseValue;
    }
    let days = 0;
    let hours = 0;
    let minutes = 0;
    const daysValue = readField(args, 'addDays');
    const hoursValue = readField(args, 'addHours');
    const minutesValue = readField(args, 'addMinutes');
    if (daysValue !== null) {
      if (typeof daysValue !== 'number' || !Number.isInteger(daysValue) || Math.abs(daysValue) > 3650) {
        return ToolResult.failure('addDays 必须是 -3650 到 3650 的整数');
      }
      days = daysValue;
    }
    if (hoursValue !== null) {
      if (typeof hoursValue !== 'number' || !Number.isInteger(hoursValue) || Math.abs(hoursValue) > 87600) {
        return ToolResult.failure('addHours 必须是 -87600 到 87600 的整数');
      }
      hours = hoursValue;
    }
    if (minutesValue !== null) {
      if (typeof minutesValue !== 'number' || !Number.isInteger(minutesValue) || Math.abs(minutesValue) > 5256000) {
        return ToolResult.failure('addMinutes 必须是 -5256000 到 5256000 的整数');
      }
      minutes = minutesValue;
    }
    const result = base + ((days * 24 + hours) * 60 + minutes) * 60 * 1000;
    const resultDate = new Date(result);
    if (Number.isNaN(resultDate.getTime())) {
      return ToolResult.failure('计算结果超出有效时间范围');
    }
    return ToolResult.success(`基准时间：${formatDateTime(base)}\n` +
      `结果时间：${describeLocalNow(resultDate)}\n时间戳（毫秒）：${result}`);
  }
}

/**
 * 安全算术计算。
 */
export class CalculateTool implements AgentTool {
  readonly name: string = 'calculate';
  readonly description: string = '计算算术表达式，支持 + - * / % ^ 和括号。用于精确计算，避免模型心算错误。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('math', 'time', true, false,
    ['计算', '算一下', '等于多少', '乘法', '除法', '加减', '百分比']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['expression'] = propSchema('string', '算术表达式，例如 (12.5 + 7) * 3 / 2。');
    this.parameters = objectSchema(props, ['expression']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const expression = readString(args, 'expression', '').trim();
    if (expression.length === 0) {
      return ToolResult.failure('缺少算术表达式');
    }
    try {
      const value = evaluateArithmetic(expression);
      return ToolResult.success(`计算结果：${formatNumber(value)}`);
    } catch (err) {
      return ToolResult.failure(`计算失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 常用单位换算。
 */
export class ConvertUnitsTool implements AgentTool {
  readonly name: string = 'convert_units';
  readonly description: string = '换算常用单位：长度、质量、数据大小、时间、体积与温度（C/F/K）。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('math', 'time', true, false,
    ['换算', '转换', '单位', '公里', '英里', '公斤', '温度', '摄氏度', '华氏度', 'MB', 'GB']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['value'] = propSchema('number', '待换算的数值。');
    props['fromUnit'] = propSchema('string', '源单位，例如 km、mi、kg、lb、GB、C、F。');
    props['toUnit'] = propSchema('string', '目标单位。');
    this.parameters = objectSchema(props, ['value', 'fromUnit', 'toUnit']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const valueField = readField(args, 'value');
    if (typeof valueField !== 'number' || Number.isNaN(valueField)) {
      return ToolResult.failure('参数 value 必须是数字');
    }
    const fromUnit = readString(args, 'fromUnit', '').trim();
    const toUnit = readString(args, 'toUnit', '').trim();
    if (fromUnit.length === 0 || toUnit.length === 0) {
      return ToolResult.failure('请提供 fromUnit 与 toUnit');
    }
    try {
      const converted = convertUnitsValue(valueField, fromUnit, toUnit);
      return ToolResult.success(`${formatNumber(valueField)} ${fromUnit} = ${formatNumber(converted)} ${toUnit}`);
    } catch (err) {
      return ToolResult.failure(errorMessage(err as Object));
    }
  }
}
