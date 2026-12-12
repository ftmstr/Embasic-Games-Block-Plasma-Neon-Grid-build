import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/ads/ad_coordinator.dart';
import '../../../lib/features/ads/ad_gateway.dart';
import '../../../lib/features/ads/ad_ledger.dart';
import 'ad_coordinator_test.dart' show FakeClock, FakeStore, FakeGateway, Fixture;

// This marker means assertions returned; the runner's own named result and
// terminal status are still required for acceptance.
void hardeningTest(String name, Future<void> Function() body) {
  test('ADS02-A-HARDENING $name', () async {
    await body();
    // ignore: avoid_print
    print('ADS02_A_ASSERTIONS_COMPLETED HARDENING $name');
  });
}

class RecordingStore extends FakeStore {
  final attempts = <({int? expected, AdLedger next})>[];
  @override
  Future<bool> compareAndSwap(int? expectedRevision, AdLedger next) {
    attempts.add((expected: expectedRevision, next: next));
    return super.compareAndSwap(expectedRevision, next);
  }
}

class CorruptReadStore extends FakeStore {
  int writes = 0;
  @override
  Future<AdLedger?> read() async => throw const FormatException('invalid ledger');
  @override
  Future<bool> compareAndSwap(int? expectedRevision, AdLedger next) async {
    writes++;
    return super.compareAndSwap(expectedRevision, next);
  }
}

class ObservingGateway extends FakeGateway {
  ObservingGateway(this.store);
  final FakeStore store;
  AdLedger? atInvocation;
  @override
  void show(AdReservation reservation, void Function(AdEvent) callback) {
    atInvocation = store.value;
    super.show(reservation, callback);
  }
}

class Harness {
  Harness(this.store, {FakeGateway? gateway}) : gateway = gateway ?? FakeGateway();
  final FakeStore store;
  final FakeClock clock = FakeClock();
  final FakeGateway gateway;
  late final coordinator = AdCoordinator(store, clock, gateway,
      () => const AdLiveState.adultReady(1),
      displayTimeout: const Duration(seconds: 30));
  Future<void> start() async {
    expect(await coordinator.enroll('enrollment', trusted: true), isTrue);
    expect(await coordinator.startSession(2, trusted: true), isTrue);
    for (var i = 0; i < 3; i++) { await offer(); }
    clock.ms = 420000;
  }
  Future<String> offer() async {
    final run = (await coordinator.registerGame(1))!;
    return coordinator.complete(GameCompletion(run, durable: true, genuine: true));
  }
  Future<void> close() async {
    gateway.event(AdEventKind.dismissed);
    await coordinator.drain();
  }
  Future<void> firstThreeCharges() async {
    await start();
    expect(await offer(), 'ALLOW'); await close();
    clock.ms += 420000;
    for (var i = 0; i < 2; i++) { await offer(); }
    expect(await offer(), 'ALLOW'); await close();
    expect(await coordinator.startSession(3, trusted: true), isTrue);
    clock.ms += 420000;
    for (var i = 0; i < 2; i++) { await offer(); }
    expect(await offer(), 'ALLOW'); await close();
    clock.ms += 420000;
    for (var i = 0; i < 2; i++) { await offer(); }
    expect(store.value!.dayBudgetUsed, 3);
    expect(store.value!.sessionBudgetUsed, 1);
  }
}

void main() {
  hardeningTest('ATOMIC-02 CAPS-06 distinct candidates last daily slot', () async {
    final store = RecordingStore();
    final h = Harness(store);
    await h.firstThreeCharges();
    final a = (await h.coordinator.registerGame(1))!;
    final otherGateway = FakeGateway();
    final other = AdCoordinator(store, h.clock, otherGateway,
        () => const AdLiveState.adultReady(1));
    expect(await other.open('enrollment', minimumRevision: store.value!.revision,
        trusted: true), isTrue);
    final b = (await other.registerGame(1, abandonPrevious: true))!;
    expect(a.gameSeq, isNot(b.gameSeq));
    final before = store.value!;
    final gate = Completer<void>();
    store.attempts.clear(); store.pause = gate;
    final pendingA = h.coordinator.complete(GameCompletion(a, durable: true, genuine: true));
    final pendingB = other.complete(GameCompletion(b, durable: true, genuine: true));
    try {
      await Future<void>.delayed(Duration.zero);
      expect(store.attempts.length, 2);
      expect(store.attempts.map((x) => x.next.activeReservation!.gameSeq).toSet(),
          {a.gameSeq, b.gameSeq});
      expect(store.attempts.every((x) => x.next.dayBudgetUsed == 4 && x.next.sessionBudgetUsed == 2), isTrue);
      expect(store.value!.revision, before.revision);
    } finally { gate.complete(); store.pause = null; }
    final outcomes = await Future.wait([pendingA, pendingB]);
    expect(outcomes, ['DENY_STORAGE', 'ALLOW']);
    expect(h.gateway.shows, 3); expect(otherGateway.shows, 1);
    expect(store.value!.revision, before.revision + 1);
    expect(store.value!.dayBudgetUsed, 4); expect(store.value!.sessionBudgetUsed, 2);
    expect(store.value!.dayImpressions, 0);
    otherGateway.event(AdEventKind.dismissed); await other.drain();
  });
  hardeningTest('ENROLLMENT-04 corrupt read never overwritten', () async {
    final store = CorruptReadStore(); final clock = FakeClock(); final gateway = FakeGateway();
    final c = AdCoordinator(store, clock, gateway, () => const AdLiveState.adultReady(1));
    expect(await c.open('enrollment', minimumRevision: 0, trusted: true), isFalse);
    expect(await c.enroll('enrollment', trusted: true), isFalse);
    expect(await c.registerGame(1), isNull); expect(store.writes, 0); expect(gateway.shows, 0);
  });
  hardeningTest('ATOMIC-06 committed charge exists at gateway handoff', () async {
    final store = FakeStore(); final gateway = ObservingGateway(store); final h = Harness(store, gateway: gateway);
    await h.start(); expect(await h.offer(), 'ALLOW');
    final at = gateway.atInvocation!;
    expect(at.activeReservation!.matches(gateway.token!), isTrue);
    expect(at.revision, gateway.token!.issuedRevision);
    expect(at.activeRun, isNull); expect(at.dayBudgetUsed, 1);
    expect(at.dayImpressions, 0); expect(gateway.shows, 1); await h.close();
  });
  hardeningTest('ATOMIC-08 lost ACK before show new coordinator denies replay', () async {
    final f = Fixture(); await f.warm(); final r = await f.run();
    f.store.lostAck = true; expect(await f.complete(r), isNot('ALLOW'));
    f.store.lostAck = false; final charged = f.store.value!;
    expect(charged.activeReservation, isNotNull); expect(charged.dayBudgetUsed, 1);
    final next = AdCoordinator(f.store, f.clock, f.gateway, () => f.live);
    expect(await next.open('enrollment', minimumRevision: charged.revision, trusted: true), isFalse);
    expect(await next.registerGame(1), isNull); expect(f.gateway.shows, 0);
    expect(f.store.value!.toJson(), charged.toJson());
  });
  hardeningTest('ATOMIC-09 simulated owner loss during showing retains charge', () async {
    final f = Fixture(); await f.warm(); expect(await f.offer(), 'ALLOW');
    final charged = f.store.value!;
    f.coordinator.expire(); // no process kill or actual disk durability claimed
    final next = AdCoordinator(f.store, f.clock, f.gateway, () => f.live);
    expect(await next.open('enrollment', minimumRevision: charged.revision, trusted: true), isFalse);
    f.gateway.event(AdEventKind.impression); await f.coordinator.drain();
    expect(await next.registerGame(1), isNull); expect(f.gateway.shows, 1);
    expect(f.store.value!.toJson(), charged.toJson());
  });
  hardeningTest('CALLBACK-06 late dismissal and impression after expiry ignored', () async {
    final f = Fixture(); await f.warm(); expect(await f.offer(), 'ALLOW');
    f.coordinator.expire(); final before = f.store.value!;
    f.gateway.event(AdEventKind.dismissed); f.gateway.event(AdEventKind.impression);
    await f.coordinator.drain(); expect(f.store.value!.toJson(), before.toJson());
    expect(await f.coordinator.registerGame(1), isNull); expect(f.gateway.shows, 1);
  });
  hardeningTest('CALLBACK-03 stale prior token cannot dismiss new reservation', () async {
    final f = Fixture(); await f.warm(); expect(await f.offer(), 'ALLOW');
    final old = f.gateway.token!; await f.terminal(); f.clock.ms += 420000;
    await f.offer(); await f.offer(); expect(await f.offer(), 'ALLOW');
    final current = f.gateway.token!; expect(current.id, isNot(old.id));
    final before = f.store.value!;
    f.gateway.event(AdEventKind.dismissed, old); await f.coordinator.drain();
    expect(f.store.value!.toJson(), before.toJson());
    f.gateway.event(AdEventKind.impression); await f.coordinator.drain();
    expect(f.store.value!.dayImpressions, 1); await f.terminal();
  });
  for (final value in <Object>[1.0, '1']) {
    hardeningTest('SCHEMA-02 reject ${value.runtimeType} integer field', () async {
      final l = AdLedger.enrolled('e', FakeClock().sample()!);
      expect(() => AdLedger.fromJson({...l.toJson(), 'revision': value}), throwsFormatException);
    });
  }
  for (final scope in ['day', 'session']) {
    hardeningTest('SCHEMA-06 reject previous $scope reservation', () async {
      final f = Fixture(); await f.warm(); expect(await f.offer(), 'ALLOW');
      final l = f.store.value!; final t = l.activeReservation!;
      final stale = AdReservation(t.epoch, t.gameSeq, t.routeGeneration,
          scope == 'session' ? t.sessionId - 1 : t.sessionId,
          scope == 'day' ? '2026-12-10' : t.dayKey, t.issuedRevision, t.monotonicAnchor);
      expect(() => AdLedger.fromJson({...l.toJson(), 'activeReservation': stale.toJson()}), throwsFormatException);
      await f.terminal();
    });
  }
  hardeningTest('GUARDS-11 midnight during CAS prevents handoff', () async {
    final f = Fixture(); await f.warm(); final r = await f.run();
    final gate = Completer<void>(); f.store.pause = gate;
    final pending = f.complete(r); await Future<void>.delayed(Duration.zero);
    f.clock.ms = 12 * 60 * 60 * 1000; gate.complete(); f.store.pause = null;
    expect(await pending, 'DENY_CLOCK'); expect(f.gateway.shows, 0);
    expect(f.store.value!.dayBudgetUsed, 1); expect(f.store.value!.activeReservation, isNotNull);
  });
  hardeningTest('ISOLATION-03 deterministic event replay ledger and decisions', () async {
    Future<({List<String> decisions, Map<String, Object?> ledger})> replay() async {
      final f = Fixture(); await f.warm(); final decisions = <String>[await f.offer()];
      f.gateway.event(AdEventKind.impression); f.gateway.event(AdEventKind.impression);
      await f.coordinator.drain(); await f.terminal(); f.clock.ms += 420000;
      for (var i = 0; i < 3; i++) { decisions.add(await f.offer()); }
      await f.terminal(); return (decisions: decisions, ledger: f.store.value!.toJson());
    }
    final first = await replay(); final second = await replay();
    expect(first.decisions, ['ALLOW', 'DENY_GAME_GAP', 'DENY_GAME_GAP', 'ALLOW']);
    expect(first.decisions, second.decisions); expect(first.ledger, second.ledger);
  });
  hardeningTest('ATOMIC-07 synchronous invalidation during stalled CAS fake seam', () async {
    final f = Fixture(); await f.warm(); final r = await f.run();
    final gate = Completer<void>(); f.store.pause = gate; final pending = f.complete(r);
    await Future<void>.delayed(Duration.zero);
    var completed = false; unawaited(pending.then((_) { completed = true; }));
    f.coordinator.invalidate(); expect(completed, isFalse); // does not await storage
    gate.complete(); f.store.pause = null;
    expect(await pending, isNot('ALLOW')); expect(f.gateway.shows, 0);
    // Actual UI Retry / core save remains deferred to B.
  });
}
