import 'ad_ledger.dart';

enum AdEventKind { impression, dismissed, failed, reward }
final class AdEvent {
  const AdEvent(this.reservation, this.kind);
  final AdReservation reservation;
  final AdEventKind kind;
}
/// Fake-only seam. Invocation is synchronous, must not wait for fill or queue
/// delayed shows; callbacks can arrive asynchronously. No real adapter exists.
abstract interface class AdGateway {
  void show(AdReservation reservation, void Function(AdEvent) callback);
}
