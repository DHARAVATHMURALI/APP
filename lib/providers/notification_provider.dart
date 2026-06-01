import 'package:flutter/foundation.dart';

class NotificationProvider extends ChangeNotifier {
  String? _highlightedId;
  String? _highlightedType;

  String? get highlightedId   => _highlightedId;
  String? get highlightedType => _highlightedType;

  /// Highlight the card identified by [id] + [type] and trigger the glow
  /// animation. The highlight auto-clears after the animation finishes (~2 s).
  ///
  /// [type] values:
  ///   'announcement' — matches AnnouncementCard
  ///   'alert'        — matches AlertCard
  void highlightCard(String id, String type) {
    _highlightedId   = id;
    _highlightedType = type;
    notifyListeners();

    // Auto-clear after REST API has had time to load the card (~6 s)
    Future.delayed(const Duration(milliseconds: 6000), () {
      if (_highlightedId == id) {
        _highlightedId   = null;
        _highlightedType = null;
        notifyListeners();
      }
    });
  }

  void clearHighlight() {
    _highlightedId   = null;
    _highlightedType = null;
    notifyListeners();
  }
}
