import { describe, expect, it } from '@ohos/hypium';
import { CancelToken } from '../main/ets/common/CancelToken';

export default function cancelTokenTest() {
  describe('CancelToken', () => {
    it('notifiesAllListenersEvenIfOneThrows', 0, () => {
      const token = new CancelToken();
      let secondCalled = false;
      token.onCancel(() => {
        throw new Error('listener-broken');
      });
      token.onCancel(() => {
        secondCalled = true;
      });
      token.cancel();
      expect(token.cancelled).assertTrue();
      expect(secondCalled).assertTrue();
    });

    it('invokesListenerImmediatelyWhenAlreadyCancelled', 0, () => {
      const token = new CancelToken();
      token.cancel();
      let called = false;
      token.onCancel(() => {
        called = true;
      });
      expect(called).assertTrue();
    });

    it('throwsCancelledErrorOnlyAfterCancel', 0, () => {
      const token = new CancelToken();
      let threwBefore = false;
      try {
        token.throwIfCancelled();
      } catch (err) {
        threwBefore = true;
      }
      expect(threwBefore).assertFalse();
      token.cancel();
      let threwAfter = false;
      try {
        token.throwIfCancelled();
      } catch (err) {
        threwAfter = true;
      }
      expect(threwAfter).assertTrue();
    });
  });
}
