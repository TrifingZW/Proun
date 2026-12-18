import { describe, expect, it } from '@ohos/hypium';
import { asRecord, parseJsonObject, readString } from '../main/ets/common/JsonUtil';
import { SetAlarmTool } from '../main/ets/domain/tools/SetAlarmTool';
import { CallPhoneTool, isValidPhoneNumber, normalizePhoneNumber } from '../main/ets/domain/tools/CallPhoneTool';
import { SendSmsTool } from '../main/ets/domain/tools/SendSmsTool';
import { parseToolArgumentsJson, validateToolArguments } from '../main/ets/domain/tools/ToolSchema';

export default function toolSchemaTest() {
  describe('ToolSchemaValidator', () => {
    it('acceptsValidArguments', 0, () => {
      const tool = new SetAlarmTool();
      const args = parseToolArgumentsJson('{"hour":7,"minute":30,"dayOffset":1,"repeat":"daily"}');
      expect(validateToolArguments(tool.parameters, args)).assertEqual('');
    });

    it('rejectsMissingRequiredArgument', 0, () => {
      const tool = new SetAlarmTool();
      const args = parseToolArgumentsJson('{"hour":7}');
      const message = validateToolArguments(tool.parameters, args);
      expect(message.indexOf('minute') >= 0).assertTrue();
    });

    it('rejectsWrongTypeAndOutOfRange', 0, () => {
      const tool = new SetAlarmTool();
      const wrongType = validateToolArguments(tool.parameters, parseToolArgumentsJson('{"hour":"7","minute":30}'));
      expect(wrongType.indexOf('hour') >= 0).assertTrue();
      const outOfRange = validateToolArguments(tool.parameters, parseToolArgumentsJson('{"hour":24,"minute":30}'));
      expect(outOfRange.indexOf('不能大于') >= 0).assertTrue();
      const badEnum = validateToolArguments(tool.parameters,
        parseToolArgumentsJson('{"hour":7,"minute":30,"repeat":"weekly"}'));
      expect(badEnum.indexOf('repeat') >= 0).assertTrue();
    });

    it('treatsEmptyArgumentsAsObject', 0, () => {
      const args = parseToolArgumentsJson('   ');
      const count = Object.keys(args).length;
      expect(count).assertEqual(0);
    });

    it('rejectsNonObjectArguments', 0, () => {
      let threw = false;
      try {
        parseToolArgumentsJson('[1,2]');
      } catch (err) {
        threw = true;
      }
      expect(threw).assertTrue();
    });
  });

  describe('PhoneNormalization', () => {
    it('normalizesAndValidatesNumbers', 0, () => {
      const normalized = normalizePhoneNumber('+86 138-0013-8000');
      expect(normalized).assertEqual('+8613800138000');
      expect(isValidPhoneNumber(normalized)).assertTrue();
      expect(isValidPhoneNumber('12')).assertFalse();
      expect(isValidPhoneNumber('abc')).assertFalse();
    });
  });

  describe('ToolMetadata', () => {
    it('declaresExpectedToolNamesAndConfirmation', 0, () => {
      const alarm = new SetAlarmTool();
      const phone = new CallPhoneTool();
      const sms = new SendSmsTool();
      expect(alarm.name).assertEqual('set_alarm');
      expect(phone.name).assertEqual('call_phone');
      expect(sms.name).assertEqual('send_sms');
      expect(alarm.requiresConfirmation).assertFalse();
      expect(phone.requiresConfirmation).assertFalse();
      expect(sms.requiresConfirmation).assertFalse();
      const schema = asRecord(parseJsonObject(JSON.stringify(sms.parameters)));
      const required = schema === null ? null : schema['required'];
      expect(Array.isArray(required)).assertTrue();
    });
  });
}
