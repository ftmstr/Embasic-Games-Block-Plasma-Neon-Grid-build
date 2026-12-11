import 'ad_clock.dart';

final class RunIdentity {
  const RunIdentity(this.epoch, this.gameSeq, this.routeGeneration, this.sessionId);
  final String epoch;
  final int gameSeq, routeGeneration, sessionId;
  bool matches(RunIdentity other) => epoch == other.epoch && gameSeq == other.gameSeq &&
      routeGeneration == other.routeGeneration && sessionId == other.sessionId;
}
final class GameCompletion {
  const GameCompletion(this.run, {required this.durable, required this.genuine});
  final RunIdentity run;
  // Trusted proof seam only. Production binding to exact save ACK is ADS02-B.
  final bool durable, genuine;
}
final class AdReservation {
  const AdReservation(this.epoch, this.gameSeq, this.routeGeneration,
      this.sessionId, this.dayKey, this.issuedRevision, this.monotonicAnchor,
      {this.impressed = false});
  final String epoch, dayKey;
  final int gameSeq, routeGeneration, sessionId, issuedRevision, monotonicAnchor;
  final bool impressed;
  String get id => '$epoch:$sessionId:$gameSeq:$issuedRevision';
  bool matches(AdReservation x) => id == x.id && dayKey == x.dayKey &&
      routeGeneration == x.routeGeneration && monotonicAnchor == x.monotonicAnchor;
  Map<String,Object?> toJson() => {'id':id,'epoch':epoch,'gameSeq':gameSeq,
    'routeGeneration':routeGeneration,'sessionId':sessionId,'dayKey':dayKey,
    'issuedRevision':issuedRevision,'monotonicAnchor':monotonicAnchor,
    'state':impressed?'impression':'reserved'};
  AdReservation confirmed() => AdReservation(epoch,gameSeq,routeGeneration,
      sessionId,dayKey,issuedRevision,monotonicAnchor,impressed:true);
  factory AdReservation.fromJson(Map<String,Object?> m) {
    const keys={'id','epoch','gameSeq','routeGeneration','sessionId','dayKey',
      'issuedRevision','monotonicAnchor','state'};
    if(m.length!=keys.length || !keys.every(m.containsKey)) _bad();
    final state=m['state']; if(state!='reserved'&&state!='impression') _bad();
    final r=AdReservation(_string(m,'epoch'),_int(m,'gameSeq'),
      _int(m,'routeGeneration'),_int(m,'sessionId'),_string(m,'dayKey'),
      _int(m,'issuedRevision'),_int(m,'monotonicAnchor'),impressed:state=='impression');
    if(m['id']!=r.id || r.gameSeq==0 || r.sessionId==0 || r.issuedRevision==0) _bad();
    return r;
  }
}
Never _bad() => throw const FormatException('Invalid ad ledger');
int _int(Map<String,Object?> m,String key) {
  final v=m[key]; if(v is! int || v<0 || v>ClockSample.maxCounter) _bad(); return v;
}
String _string(Map<String,Object?> m,String key) {
  final v=m[key]; if(v is! String || v.isEmpty || v.length>128 || v.contains(':')) _bad(); return v;
}

/// Immutable bounded value. Scalar fields and the sole reservation are copied.
final class AdLedger {
  AdLedger._(this._data,this.activeReservation);
  final Map<String,Object?> _data;
  final AdReservation? activeReservation;
  static const _ints={'schemaVersion','revision','firstSessionId','currentSessionId',
    'nextGameSeq','completedGames','completionHighWater','lastCompletedGameSeq',
    'lastImpressionCompletionCount','sessionBudgetUsed','dayBudgetUsed',
    'sessionImpressions','dayImpressions','maxSeenWallUtc','sessionStartMonotonic',
    'lastClockMonotonic','attemptCompletionCount','opportunityHighWater'};
  static const _strings={'enrollmentEpoch','dayKey','clockEpoch','clockHealth'};
  static const _nullable={'lastImpressionAnchor','conservativeAttemptAnchor',
    'activeGameSeq','activeGameGeneration'};
  static const _keys={..._ints,..._strings,..._nullable,'offsetMinutes','activeReservation'};
  factory AdLedger.enrolled(String epoch,ClockSample s) => AdLedger.fromJson({
    'schemaVersion':1,'revision':0,'enrollmentEpoch':epoch,'firstSessionId':1,
    'currentSessionId':1,'nextGameSeq':1,'completedGames':0,'completionHighWater':0,
    'lastCompletedGameSeq':0,'lastImpressionCompletionCount':0,'sessionBudgetUsed':0,
    'dayBudgetUsed':0,'sessionImpressions':0,'dayImpressions':0,'dayKey':s.dayKey,
    'maxSeenWallUtc':s.wallUtcMs,'clockEpoch':s.epoch,'offsetMinutes':s.offsetMinutes,
    'sessionStartMonotonic':s.monotonicMs,'lastClockMonotonic':s.monotonicMs,
    'lastImpressionAnchor':null,'conservativeAttemptAnchor':null,
    'attemptCompletionCount':0,'activeGameSeq':null,'activeGameGeneration':null,
    'activeReservation':null,'opportunityHighWater':0,'clockHealth':'valid'});
  factory AdLedger.fromJson(Map<String,Object?> m) {
    if(m.length!=_keys.length || !_keys.every(m.containsKey)) _bad();
    for(final k in _ints) { _int(m,k); }
    for(final k in _strings) { _string(m,k); }
    for(final k in _nullable) { if(m[k]!=null) _int(m,k); }
    final offset=m['offsetMinutes']; if(offset is! int || offset < -840 || offset>840) _bad();
    final raw=m['activeReservation'];
    if(raw!=null && raw is! Map<String,Object?>) _bad();
    final reservation=raw==null?null:AdReservation.fromJson(raw as Map<String,Object?>);
    final copy=Map<String,Object?>.of(m);
    copy['activeReservation']=reservation==null?null:Map<String,Object?>.unmodifiable(reservation.toJson());
    final l=AdLedger._(Map<String,Object?>.unmodifiable(copy),reservation);
    l._validate(); return l;
  }
  int n(String key)=>_data[key] as int;
  int? optional(String key)=>_data[key] as int?;
  String s(String key)=>_data[key] as String;
  int get revision=>n('revision'); int get completedGames=>n('completedGames');
  int get sessionBudgetUsed=>n('sessionBudgetUsed'); int get dayBudgetUsed=>n('dayBudgetUsed');
  int get sessionImpressions=>n('sessionImpressions'); int get dayImpressions=>n('dayImpressions');
  int get currentSessionId=>n('currentSessionId'); String get epoch=>s('enrollmentEpoch');
  String get dayKey=>s('dayKey');
  ClockSample get lastClock=>ClockSample(s('clockEpoch'),n('lastClockMonotonic'),n('maxSeenWallUtc'),n('offsetMinutes'));
  Map<String,Object?> toJson()=>{..._data,'activeReservation':activeReservation?.toJson()};
  AdLedger next(Map<String,Object?> changes)=>AdLedger.fromJson({...toJson(),...changes,'revision':revision+1});
  Map<String,Object?> clockFields(ClockSample sample)=>{
    'maxSeenWallUtc':sample.wallUtcMs,'lastClockMonotonic':sample.monotonicMs,
    'clockEpoch':sample.epoch,'offsetMinutes':sample.offsetMinutes};
  RunIdentity? get activeRun => optional('activeGameSeq')==null?null:
      RunIdentity(epoch,optional('activeGameSeq')!,optional('activeGameGeneration')!,currentSessionId);
  void _validate() {
    final last=n('lastCompletedGameSeq'), next=n('nextGameSeq');
    if(n('schemaVersion')!=1 || s('clockHealth')!='valid' || n('firstSessionId')!=1 ||
      currentSessionId<1 || next<1 || last>=next || completedGames>last ||
      n('completionHighWater')!=last || n('opportunityHighWater')!=last ||
      (completedGames==0)!=(last==0) || n('lastImpressionCompletionCount')>completedGames ||
      n('attemptCompletionCount')>completedGames || sessionBudgetUsed>2 || dayBudgetUsed>4 ||
      sessionImpressions>sessionBudgetUsed || dayImpressions>dayBudgetUsed ||
      sessionBudgetUsed>completedGames || dayBudgetUsed>completedGames ||
      (currentSessionId==1 && (sessionBudgetUsed!=0 || dayBudgetUsed!=0)) ||
      !lastClock.valid || lastClock.dayKey!=dayKey || n('sessionStartMonotonic')>lastClock.monotonicMs) _bad();
    final seq=optional('activeGameSeq'), gen=optional('activeGameGeneration');
    if((seq==null)!=(gen==null) || (seq!=null && (seq!=next-1 || seq<=last))) _bad();
    for(final key in ['lastImpressionAnchor','conservativeAttemptAnchor']) {
      final a=optional(key); if(a!=null && (a<n('sessionStartMonotonic') || a>lastClock.monotonicMs)) _bad();
    }
    final r=activeReservation;
    if(r!=null && (r.epoch!=epoch || r.sessionId!=currentSessionId || r.dayKey!=dayKey ||
      r.gameSeq!=last || r.issuedRevision>revision || r.monotonicAnchor>lastClock.monotonicMs ||
      r.monotonicAnchor!=optional('conservativeAttemptAnchor') || seq!=null ||
      sessionBudgetUsed==0 || dayBudgetUsed==0 ||
      (r.impressed && (sessionImpressions==0 || dayImpressions==0)))) _bad();
  }
}
