import 'ad_ledger.dart';

/// Atomic CAS contract across ALL writers. Null means absent, never corrupt.
/// Read corruption/unavailability must throw. Success requires committed ACK;
/// ambiguous ACK must throw. Real adapter/durability proof is ADS02-B.
abstract interface class AdLedgerStore {
  Future<AdLedger?> read();
  Future<bool> compareAndSwap(int? expectedRevision, AdLedger next);
}
