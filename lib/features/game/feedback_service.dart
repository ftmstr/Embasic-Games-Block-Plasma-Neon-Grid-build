import 'package:flutter/services.dart';

import '../../data/app_settings.dart';
import '../../domain/game_engine.dart';

enum GameFeedbackEvent {
  place,
  lineClear,
  combo,
  invalid,
  gameOver,
}

abstract class AudioOutputBackend {
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0});
}

abstract class HapticOutputBackend {
  Future<void> trigger(GameFeedbackEvent event);
}

class MethodChannelAudioOutput implements AudioOutputBackend {
  const MethodChannelAudioOutput();

  static const _channel = MethodChannel(
    'com.embasicgames.block_plasma_neon_grid/audio',
  );

  @override
  Future<void> playTone(GameFeedbackEvent event, {int combo = 0}) async {
    try {
      await _channel.invokeMethod<void>('playEffect', <String, dynamic>{
        'event': event.name,
        'combo': combo,
      });
    } on MissingPluginException {
      // Headless tests and unsupported hosts omit native audio.
    } on PlatformException {
      // Never block gameplay on audio hardware issues.
    }
  }
}

class FlutterHapticOutput implements HapticOutputBackend {
  const FlutterHapticOutput();

  @override
  Future<void> trigger(GameFeedbackEvent event) async {
    try {
      switch (event) {
        case GameFeedbackEvent.place:
          await HapticFeedback.selectionClick();
        case GameFeedbackEvent.lineClear:
        case GameFeedbackEvent.combo:
          await HapticFeedback.mediumImpact();
        case GameFeedbackEvent.invalid:
          await HapticFeedback.lightImpact();
        case GameFeedbackEvent.gameOver:
          await HapticFeedback.heavyImpact();
      }
    } on MissingPluginException {
      // Ignore on hosts without haptic bindings.
    } on PlatformException {
      // Never crash on unavailable vibrator hardware.
    }
  }
}

/// Dispatches original short plasma audio cues and subtle haptics for gameplay
/// events while honoring user mute and haptic preferences.
class GameFeedbackService {
  GameFeedbackService({
    AudioOutputBackend? audio,
    HapticOutputBackend? haptics,
    AppSettings settings = const AppSettings(),
  })  : _audio = audio ?? const MethodChannelAudioOutput(),
        _haptics = haptics ?? const FlutterHapticOutput(),
        _settings = settings;

  final AudioOutputBackend _audio;
  final HapticOutputBackend _haptics;
  AppSettings _settings;

  AppSettings get settings => _settings;

  void updateSettings(AppSettings next) {
    _settings = next;
  }

  Future<void> notifyMove(MoveResult result) async {
    if (!result.accepted) {
      await _emit(GameFeedbackEvent.invalid);
      return;
    }
    if (result.state.gameOver) {
      await _emit(GameFeedbackEvent.gameOver);
      return;
    }
    if (result.clearedRows + result.clearedColumns > 0) {
      if (result.state.combo > 1) {
        await _emit(GameFeedbackEvent.combo, combo: result.state.combo);
      } else {
        await _emit(GameFeedbackEvent.lineClear, combo: result.state.combo);
      }
      return;
    }
    await _emit(GameFeedbackEvent.place);
  }

  Future<void> _emit(GameFeedbackEvent event, {int combo = 0}) async {
    if (_settings.soundEnabled) {
      await _audio.playTone(event, combo: combo);
    }
    if (_settings.hapticsEnabled) {
      await _haptics.trigger(event);
    }
  }
}
