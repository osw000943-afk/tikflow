import '../models/metrics_models.dart';
import '../networking/api_client.dart';

/// Read-only account/quota information. Never exposes UUID or subscription
/// tokens; the backend response is mapped to a safe model.
class FriendService {
  FriendService({required this.api});

  final ApiClient api;

  FriendAccount? _cached;

  FriendAccount? get cached => _cached;

  Future<FriendAccount> refresh() async {
    final account = await api.friendMe();
    _cached = account;
    return account;
  }

  void clear() => _cached = null;
}
