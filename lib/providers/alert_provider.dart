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
    _isLoading = true;
    _fetchError = null;
    notifyListeners();

    try {
      _alerts = await api.fetchCongestionAlerts();
    } catch (e) {
      _fetchError = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }
}
