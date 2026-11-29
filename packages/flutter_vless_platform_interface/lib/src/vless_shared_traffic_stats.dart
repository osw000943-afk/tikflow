/// Real SOCKS worker counters published by the Network Extension through the
/// configured App Group. A null value means "no verified sample yet", never 0.
class VlessSharedTrafficStats {
  const VlessSharedTrafficStats({
    required this.bytesIn,
    required this.bytesOut,
    required this.updatedAt,
  });

  final int bytesIn;
  final int bytesOut;
  final DateTime updatedAt;

  factory VlessSharedTrafficStats.fromMap(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid shared traffic stats payload');
    }
    final map = Map<Object?, Object?>.from(raw);
    int readInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return 0;
    }

    final rawTime = map['updatedAt'];
    final seconds = rawTime is num ? rawTime.toDouble() : 0.0;
    return VlessSharedTrafficStats(
      bytesIn: readInt(map['bytesIn']),
      bytesOut: readInt(map['bytesOut']),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (seconds * 1000).round(),
        isUtc: true,
      ),
    );
  }
}
