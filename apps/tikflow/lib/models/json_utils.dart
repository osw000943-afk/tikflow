/// Defensive JSON readers shared by the API models.
String? readString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  return value.toString();
}

int? readInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}

double? readDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool readBool(Map<String, dynamic> json, String key, {bool fallback = false}) {
  final value = json[key];
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return fallback;
}

Map<String, dynamic>? readMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map) return value.cast<String, dynamic>();
  return null;
}

List<dynamic> readList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is List) return value;
  return const <dynamic>[];
}
