/// ADS01: offline, SDK-independent interstitial eligibility.
library;

enum AdPolicyDecision {
  allow('ALLOW'),
  invalid('DENY_INVALID'),
  disabled('DENY_DISABLED'),
  notReady('DENY_NOT_READY'),
  consent('DENY_CONSENT'),
  offline('DENY_OFFLINE'),
  background('DENY_BACKGROUND'),
  firstSession('DENY_FIRST_SESSION'),
  notDurableGameOver('DENY_NOT_DURABLE_GAME_OVER'),
  unsafeTransition('DENY_UNSAFE_TRANSITION'),
  ledgerOrClock('DENY_LEDGER_OR_CLOCK'),
  firstThreeGames('DENY_FIRST_THREE_GAMES'),
  gameGap('DENY_GAME_GAP'),
  cooldown('DENY_COOLDOWN'),
  sessionCap('DENY_SESSION_CAP'),
  dailyCap('DENY_DAILY_CAP'),
  resultAlreadyUsed('DENY_RESULT_ALREADY_USED'),
  rewardedResult('DENY_REWARDED_RESULT'),
  alreadyShowing('DENY_ALREADY_SHOWING'),
  noFill('DENY_NO_FILL');

  const AdPolicyDecision(this.code);
  final String code;
  bool get isEligible => this == allow;
}

/// Pure decision over an explicit, validated snapshot from a future trusted
/// app-owned ledger and lifecycle coordinator. No default allow values.
/// No SDK calls, clocks, timers, IO, persistence, accounts or impression
/// accounting. ALLOW is not permission to bypass reservation or show logic.
/// An unknown clock or ledger must be represented by false or invalid input.
/// elapsed_seconds is measured from last impression, or session start if none.
/// Counters and flags describe the same opportunity and must be authenticated
/// by the future coordinator; this evaluator does not authenticate them.
abstract final class SmartAdPolicy {
  static const minCompletedGames = 4;
  static const minGameGap = 3;
  static const cooldownSeconds = 420;
  static const maxSessionImpressions = 2;
  static const maxDailyImpressions = 4;

  static const _booleanKeys = {
    'enabled', 'app_ready', 'consent_can_request', 'online', 'foreground',
    'first_session', 'genuine_game_over', 'durable_game_over',
    'safe_transition', 'active_drag', 'ledger_valid', 'clock_valid',
    'ad_loaded', 'ad_showing', 'result_consumed', 'reward_on_result',
  };
  static const _counterKeys = {
    'games_completed', 'games_since_last', 'elapsed_seconds',
    'session_impressions', 'day_impressions',
  };

  static AdPolicyDecision evaluate(Map<String, Object?> input) {
    // Reject missing and unrecognized fields, nulls, wrong types and
    // negative counts before any casts. No coercion or silent defaults.
    if (input.length != _booleanKeys.length + _counterKeys.length ||
        !_booleanKeys.every((k) => input[k] is bool) ||
        !_counterKeys.every((k) => input[k] is int && (input[k] as int) >= 0)) {
      return AdPolicyDecision.invalid;
    }
    bool flag(String key) => input[key] as bool;
    int count(String key) => input[key] as int;
    if (!flag('enabled')) return AdPolicyDecision.disabled;
    if (!flag('app_ready')) return AdPolicyDecision.notReady;
    if (!flag('consent_can_request')) return AdPolicyDecision.consent;
    if (!flag('online')) return AdPolicyDecision.offline;
    if (!flag('foreground')) return AdPolicyDecision.background;
    if (flag('first_session')) return AdPolicyDecision.firstSession;
    if (!flag('genuine_game_over') || !flag('durable_game_over')) {
      return AdPolicyDecision.notDurableGameOver;
    }
    if (!flag('safe_transition') || flag('active_drag')) {
      return AdPolicyDecision.unsafeTransition;
    }
    if (!flag('ledger_valid') || !flag('clock_valid')) {
      return AdPolicyDecision.ledgerOrClock;
    }
    if (count('games_completed') < minCompletedGames) {
      return AdPolicyDecision.firstThreeGames;
    }
    if (count('games_since_last') < minGameGap) return AdPolicyDecision.gameGap;
    if (count('elapsed_seconds') < cooldownSeconds) return AdPolicyDecision.cooldown;
    if (count('session_impressions') >= maxSessionImpressions) {
      return AdPolicyDecision.sessionCap;
    }
    if (count('day_impressions') >= maxDailyImpressions) {
      return AdPolicyDecision.dailyCap;
    }
    if (flag('result_consumed')) return AdPolicyDecision.resultAlreadyUsed;
    if (flag('reward_on_result')) return AdPolicyDecision.rewardedResult;
    if (flag('ad_showing')) return AdPolicyDecision.alreadyShowing;
    if (!flag('ad_loaded')) return AdPolicyDecision.noFill;
    return AdPolicyDecision.allow;
  }
}
