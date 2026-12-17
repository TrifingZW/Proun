import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { PermissionGateway } from '../../domain/tools/PermissionGateway';

/**
 * 鸿蒙运行时权限网关：读取授权状态并在前台向用户申请权限。
 */
export class HarmonyPermissionGateway implements PermissionGateway {
  private context: common.Context;

  constructor(context: common.Context) {
    this.context = context;
  }

  private tokenId(): number {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      return info.appInfo.accessTokenId;
    } catch (err) {
      return 0;
    }
  }

  async isGranted(permission: string): Promise<boolean> {
    try {
      const status = abilityAccessCtrl.createAtManager().checkAccessTokenSync(
        this.tokenId(), permission as Permissions
      );
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (err) {
      return false;
    }
  }

  async ensure(permission: string): Promise<boolean> {
    if (await this.isGranted(permission)) {
      return true;
    }
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const result = await manager.requestPermissionsFromUser(
        this.context as common.UIAbilityContext, [permission as Permissions]
      );
      if (result.authResults.length > 0 && result.authResults[0] === 0) {
        return true;
      }
    } catch (err) {
    }
    return this.isGranted(permission);
  }
}
