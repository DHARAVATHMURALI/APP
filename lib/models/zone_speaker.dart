// lib/models/zone_speaker.dart
//
// Models for railway station zones and the Bluetooth speaker bound to each zone.
// Each staff device is assigned ONE zone.  Audio plays through the BT speaker
// bound to that zone.

import 'package:flutter/material.dart';

// ── Station Zone ─────────────────────────────────────────────────────────────

enum StationZone {
  pf1, pf2, pf3, pf4, pf5, pf6, pf7, pf8, pf9, pf10,
  entrance, exit, concourse, waitingHall, footOverBridge, enquiry, custom;

  String get displayName {
    switch (this) {
      case StationZone.pf1:           return 'Platform 1';
      case StationZone.pf2:           return 'Platform 2';
      case StationZone.pf3:           return 'Platform 3';
      case StationZone.pf4:           return 'Platform 4';
      case StationZone.pf5:           return 'Platform 5';
      case StationZone.pf6:           return 'Platform 6';
      case StationZone.pf7:           return 'Platform 7';
      case StationZone.pf8:           return 'Platform 8';
      case StationZone.pf9:           return 'Platform 9';
      case StationZone.pf10:          return 'Platform 10';
      case StationZone.entrance:      return 'Entrance';
      case StationZone.exit:          return 'Exit';
      case StationZone.concourse:     return 'Concourse';
      case StationZone.waitingHall:   return 'Waiting Hall';
      case StationZone.footOverBridge: return 'Foot Over Bridge';
      case StationZone.enquiry:       return 'Enquiry / Help Desk';
      case StationZone.custom:        return 'Custom Zone';
    }
  }

  String get shortName {
    switch (this) {
      case StationZone.pf1:           return 'PF 1';
      case StationZone.pf2:           return 'PF 2';
      case StationZone.pf3:           return 'PF 3';
      case StationZone.pf4:           return 'PF 4';
      case StationZone.pf5:           return 'PF 5';
      case StationZone.pf6:           return 'PF 6';
      case StationZone.pf7:           return 'PF 7';
      case StationZone.pf8:           return 'PF 8';
      case StationZone.pf9:           return 'PF 9';
      case StationZone.pf10:          return 'PF 10';
      case StationZone.entrance:      return 'ENT';
      case StationZone.exit:          return 'EXIT';
      case StationZone.concourse:     return 'CONC';
      case StationZone.waitingHall:   return 'WAIT';
      case StationZone.footOverBridge: return 'FOB';
      case StationZone.enquiry:       return 'ENQ';
      case StationZone.custom:        return 'ZONE';
    }
  }

  IconData get icon {
    switch (this) {
      case StationZone.pf1:
      case StationZone.pf2:
      case StationZone.pf3:
      case StationZone.pf4:
      case StationZone.pf5:
      case StationZone.pf6:
      case StationZone.pf7:
      case StationZone.pf8:
      case StationZone.pf9:
      case StationZone.pf10:
        return Icons.train;
      case StationZone.entrance:
        return Icons.login;
      case StationZone.exit:
        return Icons.logout;
      case StationZone.concourse:
        return Icons.store;
      case StationZone.waitingHall:
        return Icons.chair;
      case StationZone.footOverBridge:
        return Icons.stairs;
      case StationZone.enquiry:
        return Icons.help_outline;
      case StationZone.custom:
        return Icons.location_on;
    }
  }

  // All platform zones
  static List<StationZone> get platforms => [
        pf1, pf2, pf3, pf4, pf5, pf6, pf7, pf8, pf9, pf10
      ];

  // All non-platform zones
  static List<StationZone> get areas => [
        entrance, exit, concourse, waitingHall, footOverBridge, enquiry, custom
      ];
}

// ── Bluetooth Device Info ─────────────────────────────────────────────────────

class BluetoothDeviceInfo {
  final String name;
  final String address; // MAC address (XX:XX:XX:XX:XX:XX)
  final bool isConnected; // A2DP profile connected

  const BluetoothDeviceInfo({
    required this.name,
    required this.address,
    this.isConnected = false,
  });

  BluetoothDeviceInfo copyWith({bool? isConnected}) {
    return BluetoothDeviceInfo(
      name: name,
      address: address,
      isConnected: isConnected ?? this.isConnected,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BluetoothDeviceInfo && other.address == address;

  @override
  int get hashCode => address.hashCode;
}

// ── Zone Speaker Binding ──────────────────────────────────────────────────────

/// Represents the binding of a station zone to a specific Bluetooth speaker.
/// One binding per device — each staff phone covers one zone.
class ZoneSpeakerBinding {
  final StationZone zone;
  final String? customZoneName; // used when zone == StationZone.custom
  final String deviceAddress;
  final String deviceName;

  const ZoneSpeakerBinding({
    required this.zone,
    this.customZoneName,
    required this.deviceAddress,
    required this.deviceName,
  });

  String get zoneLabel =>
      zone == StationZone.custom && customZoneName != null
          ? customZoneName!
          : zone.displayName;

  String get shortLabel =>
      zone == StationZone.custom && customZoneName != null
          ? customZoneName!.substring(0, customZoneName!.length.clamp(0, 6)).toUpperCase()
          : zone.shortName;

  Map<String, String> toJson() => {
        'zone': zone.name,
        'customZoneName': customZoneName ?? '',
        'deviceAddress': deviceAddress,
        'deviceName': deviceName,
      };

  factory ZoneSpeakerBinding.fromJson(Map<String, String> json) {
    final zoneName = json['zone'] ?? 'pf1';
    final zone = StationZone.values.firstWhere(
      (z) => z.name == zoneName,
      orElse: () => StationZone.pf1,
    );
    return ZoneSpeakerBinding(
      zone: zone,
      customZoneName:
          json['customZoneName']?.isEmpty == true ? null : json['customZoneName'],
      deviceAddress: json['deviceAddress'] ?? '',
      deviceName: json['deviceName'] ?? 'Unknown Speaker',
    );
  }
}
