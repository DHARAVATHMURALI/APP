import 'package:flutter/foundation.dart';
import '../models/congestion_alert.dart';
import '../services/api_service.dart';

class AlertProvider extends ChangeNotifier {
  List<CongestionAlert> _alerts = [];
  bool _isLoading = false;
  String? _fetchError;

  List<CongestionAlert> get alerts {
    final copy = List<CongestionAlert>.from(_alerts);
    copy.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return copy;
  }

  bool get isLoading => _isLoading;
  String? get fetchError => _fetchError;

  Future<void> fetchFromServer(ApiService api) async {
    debugPrint('[ALERT PROVIDER] fetchFromServer() started');
    _isLoading = true;
    _fetchError = null;
    notifyListeners();

    try {
      _alerts = await api.fetchCongestionAlerts();
      debugPrint('[ALERT PROVIDER] ✓ Fetched ${_alerts.length} congestion alert(s)');
      for (final a in _alerts) {
        debugPrint('  • [${a.id}] alertId:${a.alertId}  zone:${a.zoneId}  station:${a.stationId}  updatedAt:${a.updatedAt}');
      }
    } catch (e) {
      _fetchError = e.toString();
      debugPrint('[ALERT PROVIDER] ✗ fetchFromServer error: $e');
    }

    _isLoading = false;
    notifyListeners();
  }
}
