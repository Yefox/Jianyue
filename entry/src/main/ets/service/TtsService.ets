import hilog from '@ohos.hilog';

const DOMAIN: number = 0x5A17;
const TAG: string = 'TtsService';

/**
 * 听书（TTS）服务 —— P1 骨架
 *
 * 规划说明：
 * - 用户明确保留听书功能（语速/音调/音色、定时、后台播放、播放控件）
 * - 使用鸿蒙原生 TTS 能力（@ohos.textToSpeech，此处以 speech 能力占位）
 * - 后台续播由 TtsPlaybackExtension + 后台任务承载
 * - 当前仅定义接口与状态，真机合成需 DevEco 环境联调
 */

export enum TtsPlayState {
  IDLE = 'idle',
  PLAYING = 'playing',
  PAUSED = 'paused',
  STOPPED = 'stopped'
}

export interface TtsState {
  playState: TtsPlayState;
  speed: number;   // 语速 0.5~2.0
  pitch: number;   // 音调 0.5~2.0
  timerMinutes: number; // 定时关闭（分钟），0 表示不定时
}

/**
 * 听书服务接口骨架
 * 说明：HarmonyOS 的 TTS 引擎 API 在不同 SDK 版本差异较大，
 * 本骨架统一封装接口，具体引擎绑定在 P1 真机联调时补全。
 */
export class TtsService {
  private static state: TtsState = {
    playState: TtsPlayState.IDLE,
    speed: 1.0,
    pitch: 1.0,
    timerMinutes: 0
  };

  static getState(): TtsState {
    return TtsService.state;
  }

  /** 开始朗读指定文本 */
  static speak(text: string): void {
    hilog.info(DOMAIN, TAG, 'speak length=%{public}d', text.length);
    TtsService.state.playState = TtsPlayState.PLAYING;
    // P1: 调用 textToSpeech engine.speak(text, params)
  }

  /** 暂停 */
  static pause(): void {
    TtsService.state.playState = TtsPlayState.PAUSED;
    hilog.info(DOMAIN, TAG, 'pause');
  }

  /** 继续 */
  static resume(): void {
    TtsService.state.playState = TtsPlayState.PLAYING;
    hilog.info(DOMAIN, TAG, 'resume');
  }

  /** 停止 */
  static stop(): void {
    TtsService.state.playState = TtsPlayState.STOPPED;
    hilog.info(DOMAIN, TAG, 'stop');
  }

  /** 设置语速 */
  static setSpeed(speed: number): void {
    TtsService.state.speed = Math.min(2.0, Math.max(0.5, speed));
  }

  /** 设置音调 */
  static setPitch(pitch: number): void {
    TtsService.state.pitch = Math.min(2.0, Math.max(0.5, pitch));
  }

  /** 设置定时关闭（分钟） */
  static setTimer(minutes: number): void {
    TtsService.state.timerMinutes = Math.max(0, minutes);
    // P1: 启动定时器，到点调用 stop()
  }
}
