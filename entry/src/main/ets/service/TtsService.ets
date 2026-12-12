import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';

const DOMAIN: number = 0x5A17;
const TAG: string = 'TtsService';

/**
 * 听书（TTS）服务 —— 基于鸿蒙 Core Speech Kit 的纯端侧语音合成。
 *
 * 设计说明：
 * - createEngine 是异步的，而对外 speak 接口保持同步：首次 speak 记录待朗读文本并触发
 *   引擎创建，创建完成回调里 setListener 后真正开口朗读。
 * - 语速/音调在每次 speak 时写入 SpeakParams.extraParams，改完下一次朗读立即生效。
 * - 后台播放通过 CreateEngineParams.extraParams.isBackStage = true 开启。
 * - 引擎为全局单例（系统最多允许三个），页面退出时调 release() 释放。
 * - 对外接口签名与旧骨架完全一致，ReaderPage 调用点无需改动。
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

export class TtsService {
  private static state: TtsState = {
    playState: TtsPlayState.IDLE,
    speed: 1.0,
    pitch: 1.0,
    timerMinutes: 0
  };

  private static engine: textToSpeech.TextToSpeechEngine | undefined = undefined;
  private static creating: boolean = false;
  private static pendingText: string = '';
  private static requestCounter: number = 0;
  private static timerId: number = -1;
  private static stateListener: ((playing: boolean) => void) | undefined = undefined;

  static getState(): TtsState {
    return TtsService.state;
  }

  /** 注册播放状态回调，供 UI 在朗读结束/出错时同步按钮 */
  static setPlayStateListener(listener: ((playing: boolean) => void) | undefined): void {
    TtsService.stateListener = listener;
  }

  /** 通知 UI 当前是否在朗读 */
  private static notifyState(): void {
    if (TtsService.stateListener) {
      TtsService.stateListener(TtsService.state.playState === TtsPlayState.PLAYING);
    }
  }

  /** 开始朗读指定文本（引擎未就绪时先创建，创建完自动朗读缓存文本） */
  static speak(text: string): void {
    if (text.length === 0) {
      hilog.warn(DOMAIN, TAG, 'speak skipped: empty text');
      return;
    }
    // 单次朗读上限 10000 字（系统限制），超长截断避免 401/1002300001 错误
    const safeText: string = text.length > 10000 ? text.substring(0, 10000) : text;
    TtsService.state.playState = TtsPlayState.PLAYING;
    TtsService.notifyState();

    if (TtsService.engine) {
      TtsService.doSpeak(safeText, TtsService.engine);
    } else {
      TtsService.pendingText = safeText;
      TtsService.createEngine();
    }
  }

  /** 惰性创建引擎（全局单例，并发调用只创建一次） */
  private static createEngine(): void {
    if (TtsService.creating) {
      return;
    }
    TtsService.creating = true;
    const extra: Record<string, Object> = {
      'style': 'interaction-broadcast',
      'locate': 'CN',
      'name': 'JianYueReaderTts',
      'isBackStage': true
    };
    const params: textToSpeech.CreateEngineParams = {
      language: 'zh-CN',
      person: 13,   // 凌小山女声，端侧免下载
      online: 1,    // 1 = 离线模式（当前唯一支持）
      extraParams: extra
    };
    textToSpeech.createEngine(params)
      .then((engine: textToSpeech.TextToSpeechEngine): void => {
        TtsService.engine = engine;
        TtsService.creating = false;
        engine.setListener(TtsService.buildListener());
        hilog.info(DOMAIN, TAG, 'createEngine success');
        if (TtsService.pendingText.length > 0) {
          const text: string = TtsService.pendingText;
          TtsService.pendingText = '';
          TtsService.doSpeak(text, engine);
        }
      })
      .catch((err: BusinessError): void => {
        TtsService.creating = false;
        TtsService.pendingText = '';
        TtsService.state.playState = TtsPlayState.STOPPED;
        TtsService.notifyState();
        hilog.error(DOMAIN, TAG, 'createEngine failed: %{public}d %{public}s', err.code, err.message);
      });
  }

  /** 真正调用引擎朗读，语速/音调随本次请求下发 */
  private static doSpeak(text: string, engine: textToSpeech.TextToSpeechEngine): void {
    TtsService.requestCounter += 1;
    const extra: Record<string, Object> = {
      'speed': TtsService.state.speed,
      'pitch': TtsService.state.pitch,
      'volume': 2,
      'languageContext': 'zh-CN',
      'soundChannel': 3,
      'playType': 1,
      'queueMode': 0   // 0 = 打断当前播报，立即读新文本
    };
    const params: textToSpeech.SpeakParams = {
      requestId: `jy_${TtsService.requestCounter}`,
      extraParams: extra
    };
    try {
      engine.speak(text, params);
      hilog.info(DOMAIN, TAG, 'speak requestId=%{public}s', params.requestId);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      TtsService.state.playState = TtsPlayState.STOPPED;
      hilog.error(DOMAIN, TAG, 'speak failed: %{public}d %{public}s', e.code, e.message);
    }
  }

  /** 播放回调：结束时把状态复位，供 UI 同步按钮文案 */
  private static buildListener(): textToSpeech.SpeakListener {
    return {
      onStart: (requestId: string, _response: textToSpeech.StartResponse): void => {
        hilog.info(DOMAIN, TAG, 'onStart %{public}s', requestId);
      },
      onComplete: (requestId: string, _response: textToSpeech.CompleteResponse): void => {
        hilog.info(DOMAIN, TAG, 'onComplete %{public}s', requestId);
        TtsService.state.playState = TtsPlayState.STOPPED;
        TtsService.notifyState();
      },
      onStop: (requestId: string, _response: textToSpeech.StopResponse): void => {
        hilog.info(DOMAIN, TAG, 'onStop %{public}s', requestId);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        TtsService.state.playState = TtsPlayState.STOPPED;
        TtsService.notifyState();
        hilog.error(DOMAIN, TAG, 'onError %{public}s %{public}d %{public}s',
          requestId, errorCode, errorMessage);
      }
    };
  }

  /** 暂停 */
  static pause(): void {
    if (TtsService.engine) {
      try {
        TtsService.engine.pause();
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'pause failed');
      }
    }
    TtsService.state.playState = TtsPlayState.PAUSED;
    TtsService.notifyState();
  }

  /** 继续 */
  static resume(): void {
    if (TtsService.engine && TtsService.state.playState === TtsPlayState.PAUSED) {
      try {
        TtsService.engine.resume();
        TtsService.state.playState = TtsPlayState.PLAYING;
        TtsService.notifyState();
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'resume failed');
      }
    }
  }

  /** 停止（同时清除定时） */
  static stop(): void {
    if (TtsService.engine) {
      try {
        TtsService.engine.stop();
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'stop failed');
      }
    }
    TtsService.state.playState = TtsPlayState.STOPPED;
    TtsService.pendingText = '';
    TtsService.clearTimer();
    TtsService.notifyState();
  }

  /** 设置语速 0.5~2.0（下一次朗读生效） */
  static setSpeed(speed: number): void {
    TtsService.state.speed = Math.min(2.0, Math.max(0.5, speed));
  }

  /** 设置音调 0.5~2.0（下一次朗读生效） */
  static setPitch(pitch: number): void {
    TtsService.state.pitch = Math.min(2.0, Math.max(0.5, pitch));
  }

  /** 设置定时关闭（分钟），0 表示不定时 */
  static setTimer(minutes: number): void {
    TtsService.clearTimer();
    const m: number = Math.max(0, minutes);
    TtsService.state.timerMinutes = m;
    if (m > 0) {
      TtsService.timerId = setTimeout((): void => {
        TtsService.stop();
      }, m * 60 * 1000);
    }
  }

  private static clearTimer(): void {
    if (TtsService.timerId >= 0) {
      clearTimeout(TtsService.timerId);
      TtsService.timerId = -1;
    }
  }

  /** 释放引擎（页面销毁时调用，避免占用引擎实例名额） */
  static release(): void {
    TtsService.stop();
    if (TtsService.engine) {
      try {
        TtsService.engine.shutdown();
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'shutdown failed');
      }
      TtsService.engine = undefined;
    }
  }
}
