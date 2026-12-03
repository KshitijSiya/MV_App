// lib/core/providers/connectivity_provider.dart

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';

/// Is the app online? (T05, CONVENTIONS §3)
///
/// Combines two signals:
/// - the device's network state (`connectivity_plus`): instant "no network"
/// - whether the current user's doc (the one always-open listener, in
///   [CurrentUserProvider]) is being served from the device cache: catches
///   "Wi-Fi connected, but no internet / server unreachable"
///
/// Used only for the UI (offline banner, disabled write buttons). Saves still
/// check the server themselves in `runSafeSave`.
class ConnectivityProvider extends ChangeNotifier {
  ConnectivityProvider(this._currentUser, {Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity() {
    _currentUser.addListener(_onUserChanged);
    _sub = _connectivity.onConnectivityChanged.listen(_onNetworkChanged);
    _connectivity.checkConnectivity().then(_onNetworkChanged).catchError((Object _) {});
    _onUserChanged();
  }

  /// How long the user doc may stay "from cache" while the device has a
  /// network before we call it offline. Avoids a banner flash at start-up and
  /// on short blips.
  static const Duration _cacheGrace = Duration(seconds: 4);

  final CurrentUserProvider _currentUser;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _cacheTimer;

  bool _hasNetwork = true;
  bool _serverUnreachable = false;

  /// True when the device has no network, or the server can't be reached.
  bool get isOffline => !_hasNetwork || _serverUnreachable;
  bool get isOnline => !isOffline;

  void _onNetworkChanged(List<ConnectivityResult> results) {
    final hasNetwork = results.any((r) => r != ConnectivityResult.none);
    if (hasNetwork == _hasNetwork) return;
    _hasNetwork = hasNetwork;
    notifyListeners();
  }

  void _onUserChanged() {
    final fromCache = _currentUser.isFromCache == true;
    if (!fromCache) {
      _cacheTimer?.cancel();
      _cacheTimer = null;
      _setServerUnreachable(false);
    } else if (!_serverUnreachable && _cacheTimer == null) {
      _cacheTimer = Timer(_cacheGrace, () {
        _cacheTimer = null;
        if (_currentUser.isFromCache == true) _setServerUnreachable(true);
      });
    }
  }

  void _setServerUnreachable(bool value) {
    if (value == _serverUnreachable) return;
    _serverUnreachable = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _currentUser.removeListener(_onUserChanged);
    _sub?.cancel();
    _cacheTimer?.cancel();
    super.dispose();
  }
}
