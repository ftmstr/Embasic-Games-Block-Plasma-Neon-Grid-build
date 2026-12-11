import 'dart:async';
import 'ad_clock.dart';
import 'ad_gateway.dart';
import 'ad_ledger.dart';
import 'ad_ledger_store.dart';
import 'smart_ad_policy.dart';

/// Values supplied by trusted synchronous fake lifecycle adapter, never UI data.
final class AdLiveState {
  const AdLiveState(this.routeGeneration, {this.enabled=false,this.appReady=false,
    this.consent=false,this.adult=false,this.online=false,this.foreground=false,
    this.safe=false,this.drag=true,this.loaded=false,this.reward=true,this.showing=true});
  const AdLiveState.adultReady(int generation):this(generation,enabled:true,appReady:true,
    consent:true,adult:true,online:true,foreground:true,safe:true,drag:false,
    loaded:true,reward:false,showing:false);
  final int routeGeneration;
  final bool enabled,appReady,consent,adult,online,foreground,safe,drag,loaded,reward,showing;
  AdLiveState withDenied(String flag)=>AdLiveState(routeGeneration,
    enabled:enabled&&flag!='enabled',appReady:appReady&&flag!='appReady',
    consent:consent&&flag!='consent',adult:adult&&flag!='ageUnknown'&&flag!='under18',
    online:online&&flag!='online',foreground:foreground&&flag!='foreground',
    safe:safe&&flag!='safe',drag:drag||flag=='drag',loaded:loaded&&flag!='loaded',
    reward:reward||flag=='reward',showing:showing||flag=='showing');
}

/// ADS02-A isolated candidate. The application does not instantiate this.
/// All cross-instance atomicity depends on the CAS port, not this queue.
final class AdCoordinator {
  AdCoordinator(this._store,this._clock,this._gateway,this._live,{
    this.operationTimeout=const Duration(seconds:1),this.displayTimeout=const Duration(seconds:30)});
  final AdLedgerStore _store; final AdClock _clock; final AdGateway _gateway;
  final AdLiveState Function() _live;
  final Duration operationTimeout,displayTimeout;
  AdLedger? _ledger; RunIdentity? _fresh; AdReservation? _handoff;
  bool _blocked=false; int _generation=0; Timer? _timer;
  Future<void> _tail=Future<void>.value();
  Future<T> _queue<T>(T failure,Future<T> Function() action) {
    final task=_tail.then((_) async {
      if(_blocked) return failure;
      try { return await action(); } catch (_) { _lock(); return failure; }
    });
    _tail=task.then<void>((_) {});
    return task;
  }
  Future<void> drain()=>_tail;
  void _lock(){_blocked=true;_fresh=null;_handoff=null;_timer?.cancel();}
  /// Route invalidation is synchronous, never waits for the advertising queue.
  void invalidate(){_generation++;_fresh=null;if(_handoff!=null) _lock();}
  void expire(){if(_handoff!=null) _lock();}
  Future<bool> _write(AdLedger next) async {
    final expected=_ledger?.revision;
    if((expected==null && next.revision!=0)||(expected!=null && next.revision!=expected+1)) {
      _lock();return false;
    }
    final ok=await _store.compareAndSwap(expected,next).timeout(operationTimeout);
    if(!ok||_blocked){_lock();return false;}
    _ledger=next;return true;
  }
  ClockSample? _sameDay(AdLedger l){
    final t=_clock.sample();return t!=null&&t.follows(l.lastClock)&&t.dayKey==l.dayKey?t:null;
  }
  Future<bool> enroll(String epoch,{required bool trusted})=>_queue(false,() async {
    if(!trusted||_ledger!=null) return false;
    if(await _store.read().timeout(operationTimeout)!=null) return false;
    final t=_clock.sample();if(t==null||!t.valid) return false;
    return _write(AdLedger.enrolled(epoch,t));
  });
  Future<bool> open(String epoch,{required int minimumRevision,required bool trusted})=>_queue(false,() async {
    if(!trusted||minimumRevision<0||_ledger!=null)return false;
    final l=await _store.read().timeout(operationTimeout);
    if(l==null||l.epoch!=epoch||l.revision<minimumRevision||l.activeReservation!=null){_lock();return false;}
    if(_sameDay(l)==null){_lock();return false;}
    _ledger=l;_fresh=null;return true; // restored game is not an opportunity
  });
  Future<bool> startSession(int id,{required bool trusted})=>_queue(false,() async {
    final l=_ledger;if(l==null||!trusted||id!=l.currentSessionId+1||l.activeReservation!=null)return false;
    final t=_clock.sample();if(t==null||!t.valid||t.dayKey!=l.dayKey||
      t.offsetMinutes!=l.lastClock.offsetMinutes||t.wallUtcMs<l.lastClock.wallUtcMs||
      (t.epoch==l.lastClock.epoch&&!t.follows(l.lastClock)))return false;
    _fresh=null;
    return _write(l.next({...l.clockFields(t),'currentSessionId':id,'sessionStartMonotonic':t.monotonicMs,
      'sessionBudgetUsed':0,'sessionImpressions':0,'lastImpressionAnchor':null,
      'conservativeAttemptAnchor':null,'activeGameSeq':null,'activeGameGeneration':null}));
  });
  Future<bool> advanceDay({required bool trusted})=>_queue(false,() async {
    final l=_ledger;if(l==null||!trusted||l.activeReservation!=null)return false;
    final t=_clock.sample();if(t==null||!t.follows(l.lastClock)||t.dayKey.compareTo(l.dayKey)<=0)return false;
    return _write(l.next({...l.clockFields(t),'dayKey':t.dayKey,'dayBudgetUsed':0,'dayImpressions':0}));
  });
  Future<RunIdentity?> registerGame(int routeGeneration,{bool abandonPrevious=false})=>_queue<RunIdentity?>(null,() async {
    final l=_ledger;if(l==null||l.activeReservation!=null||routeGeneration<0||
      (l.activeRun!=null&&!abandonPrevious))return null;
    final t=_sameDay(l);if(t==null){_lock();return null;}
    final generation=_generation;
    final seq=l.n('nextGameSeq');final r=RunIdentity(l.epoch,seq,routeGeneration,l.currentSessionId);
    if(!await _write(l.next({...l.clockFields(t),'nextGameSeq':seq+1,'activeGameSeq':seq,
      'activeGameGeneration':routeGeneration})))return null;
    if(generation!=_generation)return null;
    _fresh=r;return r;
  });
  String _decision(AdLedger l,ClockSample? t,AdLiveState live,RunIdentity run){
    if(!live.adult)return 'DENY_AGE';
    final lastAttempt=l.optional('conservativeAttemptAnchor');
    final lastImpression=l.optional('lastImpressionAnchor');
    var anchor=l.n('sessionStartMonotonic');
    if(lastAttempt!=null&&lastAttempt>anchor)anchor=lastAttempt;
    if(lastImpression!=null&&lastImpression>anchor)anchor=lastImpression;
    final countAnchor=l.n('attemptCompletionCount')>l.n('lastImpressionCompletionCount')?
      l.n('attemptCompletionCount'):l.n('lastImpressionCompletionCount');
    return SmartAdPolicy.evaluate({
      'enabled':live.enabled,'app_ready':live.appReady,'consent_can_request':live.consent,
      'online':live.online,'foreground':live.foreground,'first_session':l.currentSessionId==l.n('firstSessionId'),
      'genuine_game_over':true,'durable_game_over':true,
      'safe_transition':live.safe&&live.routeGeneration==run.routeGeneration,'active_drag':live.drag,
      'ledger_valid':true,'clock_valid':t!=null,'ad_loaded':live.loaded,'ad_showing':live.showing,
      'result_consumed':false,'reward_on_result':live.reward,'games_completed':l.completedGames,
      'games_since_last':l.completedGames-countAnchor,'elapsed_seconds':t==null?0:(t.monotonicMs-anchor)~/1000,
      'session_impressions':l.sessionBudgetUsed,'day_impressions':l.dayBudgetUsed}).code;
  }
  Future<String> complete(GameCompletion completion)=>_queue('DENY_BLOCKED',() async {
    final l=_ledger;final r=completion.run;
    if(l==null||_fresh==null||!_fresh!.matches(r)||l.activeRun?.matches(r)!=true||l.activeReservation!=null)return 'DENY_STALE';
    _fresh=null; // consume local proof even on failure, never reconstruct from stats
    if(!completion.durable||!completion.genuine)return 'DENY_NOT_DURABLE_GAME_OVER';
    if(_live().routeGeneration!=r.routeGeneration)return 'DENY_STALE';
    final generation=_generation;
    final t=_sameDay(l);final changes=<String,Object?>{
      if(t!=null)...l.clockFields(t),'completedGames':l.completedGames+1,
      'lastCompletedGameSeq':r.gameSeq,'completionHighWater':r.gameSeq,'opportunityHighWater':r.gameSeq,
      'activeGameSeq':null,'activeGameGeneration':null};
    final candidate=l.next(changes);
    final decision=_decision(candidate,t,_live(),r);
    if(decision!='ALLOW'||t==null){
      if(!await _write(candidate))return 'DENY_STORAGE';
      if(t==null)_lock();return decision;
    }
    final reservation=AdReservation(l.epoch,r.gameSeq,r.routeGeneration,l.currentSessionId,
      l.dayKey,l.revision+1,t.monotonicMs);
    final next=l.next({...changes,'sessionBudgetUsed':l.sessionBudgetUsed+1,
      'dayBudgetUsed':l.dayBudgetUsed+1,'conservativeAttemptAnchor':t.monotonicMs,
      'attemptCompletionCount':candidate.completedGames,'activeReservation':reservation.toJson()});
    if(!await _write(next))return 'DENY_STORAGE';
    // Synchronous final check: absolutely no await before fake gateway handoff.
    final latest=_sameDay(next);
    if(generation!=_generation||latest==null||_decision(candidate,latest,_live(),r)!='ALLOW'){
      if(latest==null){_lock();return 'DENY_CLOCK';}
      await _finish(reservation);return 'DENY_RECHECK';
    }
    _handoff=reservation;
    try {
      _timer=Timer(displayTimeout,expire);
      _gateway.show(reservation,(event){unawaited(_queue(false,()=>_event(event)));});
    }catch(_){await _finish(reservation);return 'DENY_GATEWAY';}
    return 'ALLOW';
  });
  Future<bool> _finish(AdReservation reservation) async {
    final l=_ledger;_handoff=null;_timer?.cancel();
    if(l==null||l.activeReservation?.matches(reservation)!=true)return false;
    return _write(l.next({'activeReservation':null}));
  }
  Future<bool> _event(AdEvent event) async {
    final l=_ledger;final token=_handoff;
    if(l==null||token==null||!token.matches(event.reservation)||l.activeReservation?.matches(token)!=true)return false;
    if(event.kind==AdEventKind.reward)return false;
    if(event.kind==AdEventKind.dismissed||event.kind==AdEventKind.failed)return _finish(token);
    if(l.activeReservation!.impressed)return false;
    final t=_sameDay(l);
    if(t==null||_live().routeGeneration!=token.routeGeneration){_lock();return false;}
    return _write(l.next({...l.clockFields(t),'sessionImpressions':l.sessionImpressions+1,
      'dayImpressions':l.dayImpressions+1,'lastImpressionCompletionCount':l.completedGames,
      'lastImpressionAnchor':t.monotonicMs,'activeReservation':token.confirmed().toJson()}));
  }
}
