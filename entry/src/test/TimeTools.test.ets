import { describe, expect, it } from '@ohos/hypium';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';
import {
  CalculateDatetimeTool,
  CalculateTool,
  convertUnitsValue,
  ConvertUnitsTool,
  evaluateArithmetic,
  formatNumber,
  GetCurrentTimeTool
} from '../main/ets/domain/tools/TimeTools';
import { TestToolContext } from './ToolTestDoubles';

export default function timeToolsTest() {
  const fixedNow = new Date(2026, 11, 17, 10, 30, 0).getTime();

  describe('TimeTools', () => {
    it('parsesArithmeticWithPrecedenceParenthesesAndUnary', 0, () => {
      expect(evaluateArithmetic('2 + 3 * 4')).assertEqual(14);
      expect(evaluateArithmetic('(2 + 3) * 4')).assertEqual(20);
      expect(evaluateArithmetic('2 ^ 3 ^ 2')).assertEqual(512);
      expect(evaluateArithmetic('-3 + 5')).assertEqual(2);
      expect(evaluateArithmetic('10 % 3')).assertEqual(1);
      expect(evaluateArithmetic('6 × 7 ÷ 2')).assertEqual(21);
    });

    it('rejectsInvalidArithmetic', 0, () => {
      expectThrows(() => evaluateArithmetic('1 / 0'));
      expectThrows(() => evaluateArithmetic(''));
      expectThrows(() => evaluateArithmetic('2 +'));
      expectThrows(() => evaluateArithmetic('(1 + 2'));
      expectThrows(() => evaluateArithmetic('abc'));
    });

    it('convertsCommonUnits', 0, () => {
      expect(convertUnitsValue(1, 'km', 'm')).assertEqual(1000);
      expect(convertUnitsValue(100, 'C', 'F')).assertEqual(212);
      expect(convertUnitsValue(32, 'F', 'C')).assertEqual(0);
      expect(convertUnitsValue(1, 'GB', 'MB')).assertEqual(1024);
      expect(convertUnitsValue(1, 'day', 'h')).assertEqual(24);
      expectThrows(() => convertUnitsValue(1, 'kg', 'km'));
      expectThrows(() => convertUnitsValue(1, 'unknown', 'm'));
    });

    it('formatsNumbersWithoutTrailingZeros', 0, () => {
      expect(formatNumber(12)).assertEqual('12');
      expect(formatNumber(12.5)).assertEqual('12.5');
      expect(formatNumber(0.1 + 0.2)).assertEqual('0.3');
    });

    it('executesTimeAndCalculationTools', 0, async () => {
      const context = new TestToolContext(fixedNow);
      const nowResult = await new GetCurrentTimeTool().execute({}, context);
      expect(nowResult.ok).assertTrue();
      expect(nowResult.content.indexOf('当前本地时间') >= 0).assertTrue();

      const datetimeTool = new CalculateDatetimeTool();
      const datetimeResult = await datetimeTool.execute(
        parseToolArgumentsJson('{"addDays":1,"addHours":2,"addMinutes":30}'), context
      );
      const expected = fixedNow + (26 * 60 + 30) * 60 * 1000;
      expect(datetimeResult.ok).assertTrue();
      expect(datetimeResult.content.indexOf(`${expected}`) >= 0).assertTrue();

      const badDatetime = await datetimeTool.execute(parseToolArgumentsJson('{"addDays":99999}'), context);
      expect(badDatetime.ok).assertFalse();

      const calculateResult = await new CalculateTool().execute(
        parseToolArgumentsJson('{"expression":"(12.5 + 7) * 3 / 2"}'), context
      );
      expect(calculateResult.ok).assertTrue();
      expect(calculateResult.content.indexOf('29.25') >= 0).assertTrue();
      const calculateFail = await new CalculateTool().execute(
        parseToolArgumentsJson('{"expression":"1/0"}'), context
      );
      expect(calculateFail.ok).assertFalse();

      const convertResult = await new ConvertUnitsTool().execute(
        parseToolArgumentsJson('{"value":100,"fromUnit":"C","toUnit":"F"}'), context
      );
      expect(convertResult.ok).assertTrue();
      expect(convertResult.content.indexOf('212') >= 0).assertTrue();
      const convertFail = await new ConvertUnitsTool().execute(
        parseToolArgumentsJson('{"value":1,"fromUnit":"kg","toUnit":"km"}'), context
      );
      expect(convertFail.ok).assertFalse();
    });
  });
}

function expectThrows(action: () => void): void {
  let thrown = false;
  try {
    action();
  } catch (err) {
    thrown = true;
  }
  expect(thrown).assertTrue();
}
