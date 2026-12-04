import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { common } from '@kit.AbilityKit';

/**
 * 公共反馈（对齐 Android ToastUtil + SoundUtil）
 * - 错误提示音：res/raw/qmeserror.mp3（安卓全仓唯一音效资源）
 * - 触发时机与安卓 3 参 ToastUtil.show(...) 一致：校验失败/重复/超量/权限不足
 */
export class Feedback {
  private static pool: media.SoundPool | null = null;
  private static soundId: number = -1;
  private static inited: boolean = false;

  /** 由 EntryAbility.onCreate 调用，懒加载音效池 */
  static init(context: common.UIAbilityContext): void {
    if (Feedback.inited) {
      return;
    }
    Feedback.inited = true;
    try {
      const info: audio.AudioRendererInfo = {
        usage: audio.StreamUsage.STREAM_USAGE_NOTIFICATION,
        rendererFlags: 0
      };
      media.createSoundPool(2, info).then((p: media.SoundPool): void => {
        Feedback.pool = p;
        try {
          const fd = context.resourceManager.getRawFdSync('qmeserror.mp3');
          p.load(fd.fd, fd.offset, fd.length).then((id: number): void => {
            Feedback.soundId = id;
          }).catch((): void => {});
        } catch (e) {
          // rawfile 读取失败时静默降级为无音效
        }
      }).catch((): void => {});
    } catch (e) {
      // 音频能力不可用时静默降级
    }
  }

  /** 播放错误提示音（对齐 SoundUtil.pay(R.raw.qmeserror)） */
  static error(): void {
    try {
      if (Feedback.pool !== null && Feedback.soundId >= 0) {
        Feedback.pool.play(Feedback.soundId);
      }
    } catch (e) {
      // 播放失败不影响业务流程
    }
  }
}
