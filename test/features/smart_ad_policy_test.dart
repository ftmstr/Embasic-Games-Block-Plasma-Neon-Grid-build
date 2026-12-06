import 'package:block_plasma_neon_grid/features/ads/smart_ad_policy.dart';
import 'package:flutter_test/flutter_test.dart';

// Explicit valid fixture, never used as a production default.
Map<String, Object?> eligible() => {
  'enabled': true,
  'app_ready': true,
  'consent_can_request': true,
  'online': true,
  'foreground': true,
  'first_session': false,
  'genuine_game_over': true,
  'durable_game_over': true,
  'safe_transition': true,
  'active_drag': false,
  'ledger_valid': true,
  'clock_valid': true,
  'games_completed': 4,
  'games_since_last': 3,
  'elapsed_seconds': 420,
  'session_impressions': 0,
  'day_impressions': 0,
  'ad_loaded': true,
  'ad_showing': false,
  'result_consumed': false,
  'reward_on_result': false,
};

void check(Map<String, Object?> changes, String expected) {
  final input = {...eligible(), ...changes};
  final before = Map<String, Object?>.of(input);
  final result = SmartAdPolicy.evaluate(input);
  expect(result.code, expected);
  expect(result.isEligible, expected == 'ALLOW');
  expect(input, before, reason: 'policy must not mutate its inputs');
  expect(SmartAdPolicy.evaluate(input), result,
      reason: 'same snapshot must yield the same decision');
}

void main() {
  group('ADS01 Python reference parity (34 cases)', () {
    final cases = <(String, Map<String, Object?>, String)>[
      ('exact boundaries', {}, 'ALLOW'),
      ('session below cap', {'session_impressions': 1}, 'ALLOW'),
      ('day below cap', {'day_impressions': 3}, 'ALLOW'),
      ('disabled', {'enabled': false}, 'DENY_DISABLED'),
      ('not ready', {'app_ready': false}, 'DENY_NOT_READY'),
      ('no consent', {'consent_can_request': false}, 'DENY_CONSENT'),
      ('offline', {'online': false}, 'DENY_OFFLINE'),
      ('background', {'foreground': false}, 'DENY_BACKGROUND'),
      ('first session even after many games', {'first_session': true, 'games_completed': 50}, 'DENY_FIRST_SESSION'),
      ('not genuine game over', {'genuine_game_over': false}, 'DENY_NOT_DURABLE_GAME_OVER'),
      ('volatile result', {'durable_game_over': false}, 'DENY_NOT_DURABLE_GAME_OVER'),
      ('unsafe transition', {'safe_transition': false}, 'DENY_UNSAFE_TRANSITION'),
      ('active drag', {'active_drag': true}, 'DENY_UNSAFE_TRANSITION'),
      ('invalid ledger', {'ledger_valid': false}, 'DENY_LEDGER_OR_CLOCK'),
      ('invalid clock', {'clock_valid': false}, 'DENY_LEDGER_OR_CLOCK'),
      ('first three games', {'games_completed': 3}, 'DENY_FIRST_THREE_GAMES'),
      ('two games gap', {'games_since_last': 2}, 'DENY_GAME_GAP'),
      ('419 seconds', {'elapsed_seconds': 419}, 'DENY_COOLDOWN'),
      ('session cap', {'session_impressions': 2}, 'DENY_SESSION_CAP'),
      ('day cap', {'day_impressions': 4}, 'DENY_DAILY_CAP'),
      ('consumed result', {'result_consumed': true}, 'DENY_RESULT_ALREADY_USED'),
      ('rewarded result', {'reward_on_result': true}, 'DENY_REWARDED_RESULT'),
      ('already showing', {'ad_showing': true}, 'DENY_ALREADY_SHOWING'),
      ('no fill', {'ad_loaded': false}, 'DENY_NO_FILL'),
      ('negative games', {'games_completed': -1}, 'DENY_INVALID'),
      ('negative elapsed', {'elapsed_seconds': -1}, 'DENY_INVALID'),
      ('negative session count', {'session_impressions': -1}, 'DENY_INVALID'),
      ('negative day count', {'day_impressions': -1}, 'DENY_INVALID'),
      ('unknown games', {'games_completed': null}, 'DENY_INVALID'),
      ('unknown consent', {'consent_can_request': null}, 'DENY_INVALID'),
      ('bool instead of int', {'elapsed_seconds': true}, 'DENY_INVALID'),
      ('unknown clock', {'clock_valid': null}, 'DENY_INVALID'),
      ('games do not override time', {'games_since_last': 20, 'elapsed_seconds': 419}, 'DENY_COOLDOWN'),
      ('time does not override games', {'elapsed_seconds': 86400, 'games_since_last': 2}, 'DENY_GAME_GAP'),
    ];
    for (final (name, input, expected) in cases) {
      test(name, () => check(input, expected));
    }
  });
  group('ADS01 additional fail-closed guards', () {
    for (final key in eligible().keys) {
      test('missing $key', () {
        final input = eligible()..remove(key);
        expect(SmartAdPolicy.evaluate(input).code, 'DENY_INVALID');
      });
      test('null $key', () => check({key: null}, 'DENY_INVALID'));
      test('wrong type $key', () {
        final wrong = eligible()[key] is bool ? 1 : '420';
        check({key: wrong}, 'DENY_INVALID');
      });
    }
    test('unknown field', () => check({'untrusted_override': true}, 'DENY_INVALID'));
    test('fractional elapsed', () => check({'elapsed_seconds': 420.5}, 'DENY_INVALID'));
    test('negative game gap', () => check({'games_since_last': -1}, 'DENY_INVALID'));
    test('first opportunity waits 420 seconds from session start', () {
      check({'elapsed_seconds': 0}, 'DENY_COOLDOWN');
      check({'elapsed_seconds': 419}, 'DENY_COOLDOWN');
      check({'elapsed_seconds': 420}, 'ALLOW');
    });
    test('clock rollback attestation blocks even large elapsed', () {
      check({'clock_valid': false, 'elapsed_seconds': 999999}, 'DENY_LEDGER_OR_CLOCK');
    });
    test('all first three completed games are ad free', () {
      for (var n = 0; n <= 3; n++) {
        check({'games_completed': n, 'games_since_last': n}, 'DENY_FIRST_THREE_GAMES');
      }
    });
    test('caps cannot be overridden by long wait', () {
      check({'session_impressions': 99, 'elapsed_seconds': 999999}, 'DENY_SESSION_CAP');
      check({'day_impressions': 99, 'elapsed_seconds': 999999}, 'DENY_DAILY_CAP');
    });
    test('invalid input precedes all other guards', () {
      check({'enabled': false, 'clock_valid': null}, 'DENY_INVALID');
    });
    test('combined guard precedence is stable', () {
      check({'online': false, 'active_drag': true, 'ad_loaded': false}, 'DENY_OFFLINE');
      check({'result_consumed': true, 'reward_on_result': true}, 'DENY_RESULT_ALREADY_USED');
    });
    test('recheck cannot consume opportunity or create an impression', () {
      final input = eligible();
      expect(SmartAdPolicy.evaluate(input).code, 'ALLOW');
      expect(SmartAdPolicy.evaluate(input).code, 'ALLOW');
      // Future coordinator must reserve/consume before show. Pure policy
      // deliberately does not store IDs or infer callbacks.
      input['result_consumed'] = true;
      expect(SmartAdPolicy.evaluate(input).code, 'DENY_RESULT_ALREADY_USED');
      expect(input['session_impressions'], 0);
      expect(input['day_impressions'], 0);
    });
  });
}
