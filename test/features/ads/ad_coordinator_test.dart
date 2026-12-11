import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/ads/ad_clock.dart';
import '../../../lib/features/ads/ad_coordinator.dart';
import '../../../lib/features/ads/ad_gateway.dart';
import '../../../lib/features/ads/ad_ledger.dart';
import '../../../lib/features/ads/ad_ledger_store.dart';

class FakeClock implements AdClock {
  int ms = 0;
  int wallShift = 0;
  String epoch = 'boot1';
  int offset = 0;
  bool available = true;
  static final base = DateTime.utc(2026, 12, 11, 12).millisecondsSinceEpoch;
  @override
  ClockSample? sample() => available
      ? ClockSample(epoch, ms, base + ms + wallShift, offset)
      : null;
}

class FakeStore implements AdLedgerStore {
  AdLedger? value;
  bool failRead = false, failWrite = false, lostAck = false;
  Completer<void>? pause;
  @override
  Future<AdLedger?> read() async {
    if (failRead) throw StateError('read');
    return value;
  }
  @override
  Future<bool> compareAndSwap(int? expectedRevision, AdLedger next) async {
    final gate = pause;
    if (gate != null) await gate.future;
    if (failWrite || value?.revision != expectedRevision) return false;
    value = next;
    if (lostAck) throw StateError('ambiguous');
    return true;
  }
}

class FakeGateway implements AdGateway {
  int shows = 0;
  bool throws = false;
  AdReservation? token;
  void Function(AdEvent)? emit;
  @override
  void show(AdReservation reservation, void Function(AdEvent) callback) {
    shows++;
    token = reservation;
    emit = callback;
    if (throws) throw StateError('gateway');
  }
  void event(AdEventKind kind, [AdReservation? override]) {
    emit?.call(AdEvent(override ?? token!, kind));
  }
}

class Fixture {
  final clock = FakeClock();
  final store = FakeStore();
  final gateway = FakeGateway();
  AdLiveState live = const AdLiveState.adultReady(1);
  late final coordinator = AdCoordinator(store, clock, gateway, () => live,
      operationTimeout: const Duration(milliseconds: 50),
      displayTimeout: const Duration(seconds: 1));
  Future<void> enroll() async {
    expect(await coordinator.enroll('enrollment', trusted: true), isTrue);
  }
  Future<void> later() async {
    await enroll();
    expect(await coordinator.startSession(2, trusted: true), isTrue);
  }
  Future<RunIdentity> run() async => (await coordinator.registerGame(1))!;
  Future<String> complete(RunIdentity r, {bool durable = true, bool genuine = true}) =>
      coordinator.complete(GameCompletion(r, durable: durable, genuine: genuine));
  Future<void> warm({int games = 3}) async {
    await later();
    for (var i = 0; i < games; i++) { await complete(await run()); }
    clock.ms = 420000;
  }
  Future<String> offer() async => complete(await run());
  Future<void> terminal() async {
    gateway.event(AdEventKind.dismissed);
    await coordinator.drain();
  }
}

// Preserve every assertion and name; add an explicit post-assertion marker.
// The runner terminal status and named path must also be checked.
void namedAdTest(String name, FutureOr<void> Function() body) {
  test(name, () async {
    await body();
    // ignore: avoid_print
    print('ADS02_A_ASSERTIONS_COMPLETED BASE $name');
  });
}

void main() {
  namedAdTest('ENROLLMENT-01/03 first observed session persists, never imports stats', () async {
    final f = Fixture(); await f.enroll();
    for (var i=0; i<99; i++) await f.complete(await f.run());
    f.clock.ms=420000;
    expect(await f.offer(), 'DENY_FIRST_SESSION');
    expect(f.store.value!.completedGames, 100); expect(f.gateway.shows, 0);
    expect(f.store.value!.sessionBudgetUsed, 0);
  });
  namedAdTest('ENROLLMENT-02 missing state is not enrollment proof', () async {
    final f=Fixture(); expect(await f.coordinator.enroll('e',trusted:false),isFalse);
    expect(await f.coordinator.open('e', minimumRevision:0,trusted:true),isFalse);
    expect(f.store.value,isNull);
  });
  namedAdTest('ENROLLMENT-05 unavailable read disables ads', () async {
    final f=Fixture(); f.store.failRead=true; expect(await f.coordinator.enroll('e',trusted:true),isFalse);
    expect(await f.coordinator.registerGame(1),isNull);
  });
  namedAdTest('ENROLLMENT-06 revision rollback rejected', () async {
    final f=Fixture(); await f.enroll();
    final second=AdCoordinator(f.store,f.clock,f.gateway,()=>f.live);
    expect(await second.open('enrollment', minimumRevision:99,trusted:true),isFalse);
  });
  namedAdTest('IDENTITY-01/02 exact completion recorded once', () async {
    final f=Fixture(); await f.later(); final r=await f.run();
    await f.complete(r); await f.complete(r);
    expect(f.store.value!.completedGames,1); expect(f.gateway.shows,0);
  });
  namedAdTest('IDENTITY-04 failed save never increments', () async {
    final f=Fixture(); await f.later(); final r=await f.run();
    await f.complete(r,durable:false); expect(f.store.value!.completedGames,0);
    expect(f.gateway.shows,0);
  });
  namedAdTest('IDENTITY-05 no genuine GameOver never increments', () async {
    final f=Fixture(); await f.later(); await f.complete(await f.run(),genuine:false);
    expect(f.store.value!.completedGames,0);
  });
  namedAdTest('IDENTITY-06/08 abandoned run cannot replay; identities distinct', () async {
    final f=Fixture(); await f.later(); final old=await f.run();
    expect(await f.coordinator.registerGame(1),isNull);
    final newer=(await f.coordinator.registerGame(1,abandonPrevious:true))!;
    expect(newer.gameSeq,isNot(old.gameSeq)); await f.complete(old);
    expect(f.store.value!.completedGames,0); await f.complete(newer);
    expect(f.store.value!.completedGames,1);
  });
  namedAdTest('IDENTITY-07 unknown future sequence denied', () async {
    final f=Fixture(); await f.later(); final r=await f.run();
    await f.complete(RunIdentity(r.epoch,r.gameSeq+1,r.routeGeneration,r.sessionId));
    expect(f.store.value!.completedGames,0);
  });
  for(final seconds in [419,420,421]) {
    namedAdTest('CLOCK boundary $seconds seconds', () async {
      final f=Fixture(); await f.warm(); f.clock.ms=seconds*1000;
      final result=await f.offer(); expect(result,seconds<420?'DENY_COOLDOWN':'ALLOW');
      expect(f.gateway.shows,seconds<420?0:1); if(f.gateway.shows>0) await f.terminal();
    });
  }
  for(final mode in ['wall backwards','wall forward','mono backwards','epoch change','unavailable','offset change']) {
    namedAdTest('CLOCK invalid $mode', () async {
      final f=Fixture(); await f.warm(); final r=await f.run();
      switch(mode) {
        case 'wall backwards': f.clock.wallShift=-1000000; break;
        case 'wall forward': f.clock.wallShift=86400000; break;
        case 'mono backwards': f.clock.ms=0; break;
        case 'epoch change': f.clock.epoch='boot2'; break;
        case 'unavailable': f.clock.available=false; break;
        case 'offset change': f.clock.offset=60; break;
      }
      expect(await f.complete(r),isNot('ALLOW')); expect(f.gateway.shows,0);
      expect(f.store.value!.dayBudgetUsed,0);
    });
  }
  namedAdTest('CLOCK-07 new session requires its own 420 seconds', () async {
    final f=Fixture(); await f.warm(); expect(await f.coordinator.startSession(3,trusted:true),isTrue);
    f.clock.ms+=419000; expect(await f.offer(),'DENY_COOLDOWN');
  });
  namedAdTest('CLOCK-08 trusted midnight resets day only', () async {
    final f=Fixture(); await f.warm(); expect(await f.offer(),'ALLOW'); await f.terminal();
    f.clock.ms=12*60*60*1000;
    expect(await f.coordinator.advanceDay(trusted:true),isTrue);
    expect(f.store.value!.dayBudgetUsed,0); expect(f.store.value!.sessionBudgetUsed,1);
  });
  namedAdTest('CLOCK-09 untrusted rollover retains budgets', () async {
    final f=Fixture(); await f.warm(); expect(await f.offer(),'ALLOW'); await f.terminal();
    f.clock.ms=12*60*60*1000;
    expect(await f.coordinator.advanceDay(trusted:false),isFalse); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('CAPS-02 first three games deny even after 420s', () async {
    final f=Fixture(); await f.warm(games:2); expect(await f.offer(),'DENY_FIRST_THREE_GAMES');
  });
  namedAdTest('CAPS-04/05 conservative game gap 2 vs 3', () async {
    final f=Fixture(); await f.warm(); expect(await f.offer(),'ALLOW'); await f.terminal();
    f.clock.ms+=420000;
    expect(await f.offer(),'DENY_GAME_GAP'); expect(await f.offer(),'DENY_GAME_GAP');
    expect(await f.offer(),'ALLOW'); await f.terminal();
    expect(f.store.value!.sessionBudgetUsed,2); expect(f.store.value!.sessionImpressions,0);
  });
  namedAdTest('CAPS-07 session cap and CAPS-10 verified new session', () async {
    final f=Fixture(); await f.warm(); await f.offer(); await f.terminal();
    f.clock.ms+=420000; for(var i=0;i<3;i++) await f.offer(); await f.terminal();
    f.clock.ms+=420000; for(var i=0;i<2;i++) await f.offer();
    expect(await f.offer(),'DENY_SESSION_CAP');
    expect(await f.coordinator.startSession(3,trusted:true),isTrue);
    expect(f.store.value!.sessionBudgetUsed,0); expect(f.store.value!.dayBudgetUsed,2);
  });
  namedAdTest('CAPS-08 day cap survives sessions', () async {
    final f=Fixture(); await f.warm(); await f.offer(); await f.terminal();
    for(var i=0;i<3;i++) {
      if(i==1) expect(await f.coordinator.startSession(3,trusted:true),isTrue);
      f.clock.ms+=420000; for(var j=0;j<2;j++) await f.offer();
      expect(await f.offer(),'ALLOW'); await f.terminal();
    }
    expect(await f.coordinator.startSession(4,trusted:true),isTrue);
    f.clock.ms+=420000; for(var i=0;i<2;i++) await f.offer();
    expect(await f.offer(),'DENY_DAILY_CAP'); expect(f.store.value!.dayBudgetUsed,4);
  });
  for(final flag in ['enabled','appReady','consent','ageUnknown','under18','online','foreground','safe','drag','loaded','reward','showing']) {
    namedAdTest('GUARDS $flag denies and never retries same result', () async {
      final f=Fixture(); await f.warm(); final r=await f.run();
      f.live=f.live.withDenied(flag); expect(await f.complete(r),isNot('ALLOW'));
      f.live=const AdLiveState.adultReady(1); expect(await f.complete(r),isNot('ALLOW'));
      expect(f.gateway.shows,0);
    });
  }
  namedAdTest('ATOMIC-01 concurrent same result one handoff', () async {
    final f=Fixture(); await f.warm(); final r=await f.run();
    final outcomes=await Future.wait([f.complete(r),f.complete(r)]);
    expect(outcomes.where((x)=>x=='ALLOW').length,1); expect(f.gateway.shows,1); await f.terminal();
  });
  namedAdTest('ATOMIC-03/10 two owners same revision only one CAS', () async {
    final f=Fixture(); await f.warm(); final r=await f.run();
    final other=AdCoordinator(f.store,f.clock,f.gateway,()=>f.live);
    expect(await other.open('enrollment',minimumRevision:f.store.value!.revision,trusted:true),isTrue);
    // Restored run is never a fresh opportunity for the second owner.
    final outcomes=await Future.wait([f.complete(r),other.complete(GameCompletion(r,durable:true,genuine:true))]);
    expect(outcomes.where((x)=>x=='ALLOW').length,1); expect(f.gateway.shows,1); await f.terminal();
  });
  for(final ambiguous in [false,true]) {
    namedAdTest('ATOMIC write failure ambiguous=$ambiguous', () async {
      final f=Fixture(); await f.warm(); final r=await f.run();
      f.store.failWrite=!ambiguous; f.store.lostAck=ambiguous;
      expect(await f.complete(r),isNot('ALLOW')); expect(f.gateway.shows,0);
      f.store.failWrite=false; f.store.lostAck=false;
      expect(await f.complete(r),isNot('ALLOW')); expect(f.gateway.shows,0);
    });
  }
  namedAdTest('GUARDS-10 retry during pending CAS invalidates before handoff', () async {
    final f=Fixture(); await f.warm(); final r=await f.run(); final gate=Completer<void>();
    f.store.pause=gate; final pending=f.complete(r); await Future<void>.delayed(Duration.zero);
    f.coordinator.invalidate(); gate.complete(); expect(await pending,isNot('ALLOW'));
    expect(f.gateway.shows,0); expect(f.store.value!.sessionBudgetUsed,1);
  });
  namedAdTest('ATOMIC-07 stalled CAS times out and late completion never shows', () async {
    final f=Fixture(); await f.warm(); final r=await f.run(); final gate=Completer<void>();
    f.store.pause=gate; expect(await f.complete(r),isNot('ALLOW')); gate.complete();
    await Future<void>.delayed(Duration.zero); expect(f.gateway.shows,0);
  });
  namedAdTest('ATOMIC-08/09 unresolved reservation cannot be restored as opportunity', () async {
    final f=Fixture(); await f.warm(); await f.offer();
    final other=AdCoordinator(f.store,f.clock,f.gateway,()=>f.live);
    expect(await other.open('enrollment',minimumRevision:f.store.value!.revision,trusted:true),isFalse);
    expect(f.gateway.shows,1); await f.terminal();
  });
  namedAdTest('CALLBACK-01/02 confirmed impression exactly once, no refund', () async {
    final f=Fixture(); await f.warm(); await f.offer();
    f.gateway.event(AdEventKind.impression); f.gateway.event(AdEventKind.impression);
    await f.coordinator.drain(); expect(f.store.value!.dayImpressions,1);
    await f.terminal(); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('CALLBACK-04/07 terminal before impression never invents actual', () async {
    final f=Fixture(); await f.warm(); await f.offer(); await f.terminal();
    f.gateway.event(AdEventKind.impression); await f.coordinator.drain();
    expect(f.store.value!.dayImpressions,0); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('CALLBACK-05 gateway throw retains budget and does not escape', () async {
    final f=Fixture(); await f.warm(); f.gateway.throws=true;
    expect(await f.offer(),isNot('ALLOW')); expect(f.store.value!.dayBudgetUsed,1);
    expect(f.store.value!.dayImpressions,0);
  });
  namedAdTest('CALLBACK-06 expire then late impression', () async {
    final f=Fixture(); await f.warm(); await f.offer(); f.coordinator.expire();
    f.gateway.event(AdEventKind.impression); await f.coordinator.drain();
    expect(f.store.value!.dayImpressions,0); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('CALLBACK-09 reward callback ignored', () async {
    final f=Fixture(); await f.warm(); await f.offer(); f.gateway.event(AdEventKind.reward);
    await f.coordinator.drain(); expect(f.store.value!.dayImpressions,0); await f.terminal();
  });
  namedAdTest('CALLBACK-08 failed impression write locks coordinator', () async {
    final f=Fixture(); await f.warm(); await f.offer(); f.store.failWrite=true;
    f.gateway.event(AdEventKind.impression); await f.coordinator.drain();
    expect(f.store.value!.dayImpressions,0); expect(await f.coordinator.registerGame(1),isNull);
  });
  namedAdTest('SCHEMA strict decoding and invariant violations', () {
    final l=AdLedger.enrolled('e',FakeClock().sample()!); final j=l.toJson();
    for(final delta in <Map<String,Object?>>[{'schemaVersion':2},{'extra':1},{'revision':true},{'completedGames':-1},{'dayImpressions':1},{'revision':9007199254740992},{'revision':null}]) {
      expect(()=>AdLedger.fromJson({...j,...delta}),throwsFormatException);
    }
    final missing=Map<String,Object?>.of(j)..remove('revision'); expect(()=>AdLedger.fromJson(missing),throwsFormatException);
    expect(AdLedger.fromJson(j).toJson(),j);
  });
  namedAdTest('IDENTITY-03 restored run cannot complete on newly opened coordinator', () async {
    final f=Fixture(); await f.later(); final r=await f.run();
    final other=AdCoordinator(f.store,f.clock,f.gateway,()=>f.live);
    expect(await other.open('enrollment',minimumRevision:f.store.value!.revision,trusted:true),isTrue);
    expect(await other.complete(GameCompletion(r,durable:true,genuine:true)),isNot('ALLOW'));
    expect(f.store.value!.completedGames,0);
  });
  namedAdTest('IDENTITY stale live route before completion is not counted', () async {
    final f=Fixture(); await f.later(); final r=await f.run();
    f.live=const AdLiveState.adultReady(2);
    expect(await f.complete(r),isNot('ALLOW')); expect(f.store.value!.completedGames,0);
  });
  namedAdTest('ATOMIC-03 real competing CAS on same fake store revision', () async {
    final f=Fixture(); await f.later();
    final other=AdCoordinator(f.store,f.clock,f.gateway,()=>f.live);
    expect(await other.open('enrollment',minimumRevision:f.store.value!.revision,trusted:true),isTrue);
    final before=f.store.value!.revision;
    final results=await Future.wait([f.coordinator.registerGame(1),other.registerGame(1)]);
    expect(results.whereType<RunIdentity>().length,1); expect(f.store.value!.revision,before+1);
  });
  namedAdTest('GUARDS-11 generation changes while reservation is pending', () async {
    final f=Fixture(); await f.warm(); final r=await f.run(); final gate=Completer<void>();
    f.store.pause=gate; final pending=f.complete(r); await Future<void>.delayed(Duration.zero);
    f.live=const AdLiveState.adultReady(2); gate.complete();
    expect(await pending,isNot('ALLOW')); expect(f.gateway.shows,0); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('GUARDS consent revoked during CAS prevents fake handoff', () async {
    final f=Fixture(); await f.warm(); final r=await f.run(); final gate=Completer<void>();
    f.store.pause=gate; final pending=f.complete(r); await Future<void>.delayed(Duration.zero);
    f.live=f.live.withDenied('consent'); gate.complete();
    expect(await pending,isNot('ALLOW')); expect(f.gateway.shows,0); expect(f.store.value!.dayBudgetUsed,1);
  });
  namedAdTest('CALLBACK-03 wrong route token ignored', () async {
    final f=Fixture(); await f.warm(); await f.offer(); final t=f.gateway.token!;
    final wrong=AdReservation(t.epoch,t.gameSeq,t.routeGeneration+1,t.sessionId,t.dayKey,t.issuedRevision,t.monotonicAnchor);
    f.gateway.event(AdEventKind.impression,wrong); await f.coordinator.drain();
    expect(f.store.value!.dayImpressions,0); await f.terminal();
  });
  namedAdTest('SCHEMA first-session charged budget is impossible', () {
    final l=AdLedger.enrolled('e',FakeClock().sample()!);
    expect(()=>AdLedger.fromJson({...l.toJson(),'sessionBudgetUsed':1}),throwsFormatException);
  });
  namedAdTest('SCHEMA reservation token scope mismatch rejected', () async {
    final f=Fixture(); await f.warm(); await f.offer(); final l=f.store.value!;
    final token=l.activeReservation!.toJson(); token['routeGeneration']=99; token['dayKey']='2026-12-12';
    expect(()=>AdLedger.fromJson({...l.toJson(),'activeReservation':token}),throwsFormatException);
    await f.terminal();
  });
  namedAdTest('CAPS-09 retry invalidation does not reset session/day budget', () async {
    final f=Fixture(); await f.warm(); await f.offer(); await f.terminal();
    final old=f.store.value!; f.coordinator.invalidate();
    expect(f.store.value!.sessionBudgetUsed,old.sessionBudgetUsed);
    expect(f.store.value!.dayBudgetUsed,old.dayBudgetUsed);
    expect(f.store.value!.currentSessionId,old.currentSessionId);
  });
  namedAdTest('ISOLATION-03 immutable snapshot JSON roundtrip', () async {
    final f=Fixture(); await f.warm(); final l=f.store.value!; final j=l.toJson();
    j['completedGames']=99;
    expect(l.completedGames,3); expect(AdLedger.fromJson(l.toJson()).toJson(),l.toJson());
  });

}
