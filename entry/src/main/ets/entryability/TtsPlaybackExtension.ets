import ServiceExtensionAbility from '@ohos.app.ability.ServiceExtensionAbility';
import Want from '@ohos.app.ability.Want';
import hilog from '@ohos.hilog';

const DOMAIN: number = 0x5A17;
const TAG: string = 'TtsPlaybackExtension';

/**
 * 听书后台播放服务（P1 骨架）
 * 当前仅占位：真正的 TTS 合成与后台音频任务在 TtsService 中实现，
 * 本扩展在后续版本用于后台保活与锁屏控件联动。
 */
export default class TtsPlaybackExtension extends ServiceExtensionAbility {
  onCreate(want: Want): void {
    hilog.info(DOMAIN, TAG, 'TtsPlaybackExtension onCreate');
  }

  onRequest(want: Want, startId: number): void {
    hilog.info(DOMAIN, TAG, 'onRequest startId=%{public}d', startId);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
