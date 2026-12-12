/// Trusted adapter seam. No system clock access in ADS02-A.
abstract interface class AdClock {
  ClockSample? sample();
}

final class ClockSample {
  const ClockSample(this.epoch, this.monotonicMs, this.wallUtcMs, this.offsetMinutes);
  final String epoch;
  final int monotonicMs, wallUtcMs, offsetMinutes;
  static const maxCounter = 9007199254740991;
  bool get valid => epoch.isNotEmpty && epoch.length <= 128 &&
      monotonicMs >= 0 && monotonicMs <= maxCounter &&
      wallUtcMs >= 0 && wallUtcMs <= 253402214399999 &&
      offsetMinutes >= -840 && offsetMinutes <= 840;
  String get dayKey {
    if (!valid) throw const FormatException('Invalid clock sample');
    final d = DateTime.fromMillisecondsSinceEpoch(
        wallUtcMs + offsetMinutes * 60000, isUtc: true);
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Proposed A-stage corroboration tolerance: 1s. Real boot/time-zone proof
  /// and adapter calibration remain ADS02-B. Never infer a trusted day reset.
  bool follows(ClockSample previous) => valid && previous.valid &&
      epoch == previous.epoch && offsetMinutes == previous.offsetMinutes &&
      monotonicMs >= previous.monotonicMs && wallUtcMs >= previous.wallUtcMs &&
      ((monotonicMs - previous.monotonicMs) -
          (wallUtcMs - previous.wallUtcMs)).abs() <= 1000;
}
