// lib/screens/speaker_setup_screen.dart
//
// Full-screen interface for:
//   1. Choosing MY ZONE  (PF1 … PF10, Entrance, Exit, etc.)
//   2. Scanning paired BT devices
//   3. Binding a device to the zone
//   4. Viewing / removing the current binding

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../models/zone_speaker.dart';
import '../providers/bluetooth_provider.dart';
import '../theme/app_theme.dart';

class SpeakerSetupScreen extends StatefulWidget {
  const SpeakerSetupScreen({super.key});

  @override
  State<SpeakerSetupScreen> createState() => _SpeakerSetupScreenState();
}

class _SpeakerSetupScreenState extends State<SpeakerSetupScreen> {
  StationZone _selectedZone = StationZone.pf1;
  String _customZoneName = '';
  final _customZoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Pre-select zone from existing binding
    final bt = context.read<BluetoothProvider>();
    if (bt.binding != null) {
      _selectedZone = bt.binding!.zone;
      if (bt.binding!.customZoneName != null) {
        _customZoneName = bt.binding!.customZoneName!;
        _customZoneController.text = _customZoneName;
      }
    }
    // Kick off initial scan
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BluetoothProvider>().refreshPairedDevices();
    });
  }

  @override
  void dispose() {
    _customZoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.bluetooth, color: AppColors.railBlue, size: 22),
            SizedBox(width: 8),
            Text('Speaker & Zone Setup'),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Consumer<BluetoothProvider>(
        builder: (context, bt, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [

              // ── Current binding status ─────────────────────────────────
              if (bt.hasBound) ...[
                _BindingStatusCard(bt: bt),
                const SizedBox(height: 20),
              ],

              // ── Permission not granted banner ──────────────────────────
              if (!bt.permissionGranted && bt.error != null &&
                  bt.error!.toLowerCase().contains('permission')) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.priorityHigh.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.priorityHigh.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.bluetooth_disabled,
                              color: AppColors.priorityHigh, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Bluetooth Permission Required',
                            style: TextStyle(
                              color: AppColors.priorityHigh,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Grant Bluetooth permission to scan for paired speakers.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.settings, size: 16),
                              label: const Text('Open App Settings'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.railBlue,
                                side: const BorderSide(
                                    color: AppColors.railBlue),
                              ),
                              onPressed: () => openAppSettings(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Try Again'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.railBlue,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => bt.refreshPairedDevices(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // ── BT disabled warning ────────────────────────────────────
              if (!bt.btEnabled) ...[
                const _WarningBanner(
                  icon: Icons.bluetooth_disabled,
                  message: 'Bluetooth is off. Enable it in device settings, then come back here.',
                ),
                const SizedBox(height: 20),
              ],

              // ── Error banner (non-permission errors) ───────────────────
              if (bt.error != null &&
                  !bt.error!.toLowerCase().contains('permission')) ...[
                _WarningBanner(
                  icon: Icons.error_outline,
                  message: bt.error!,
                  isError: true,
                ),
                const SizedBox(height: 20),
              ],

              // ── Section 1: My Zone ─────────────────────────────────────
              const _SectionHeader(
                title: 'STEP 1 — MY ZONE',
                subtitle: 'Select the zone this device announces for.',
              ),
              const SizedBox(height: 10),
              _ZoneSelector(
                selected: _selectedZone,
                onSelected: (zone) => setState(() => _selectedZone = zone),
              ),

              if (_selectedZone == StationZone.custom) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customZoneController,
                  decoration: const InputDecoration(
                    labelText: 'Custom Zone Name',
                    hintText: 'e.g. Bay 3, VIP Lounge...',
                    prefixIcon: Icon(Icons.edit_location_alt,
                        color: AppColors.textSecondary),
                  ),
                  style: const TextStyle(color: AppColors.textPrimary),
                  onChanged: (v) => setState(() => _customZoneName = v.trim()),
                ),
              ],

              const SizedBox(height: 24),

              // ── Section 2: Pair BT devices ─────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const _SectionHeader(
                    title: 'STEP 2 — SELECT SPEAKER',
                    subtitle: 'Choose the Bluetooth speaker for this zone.',
                  ),
                  IconButton(
                    onPressed: bt.isScanning
                        ? null
                        : () => bt.refreshPairedDevices(),
                    icon: bt.isScanning
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: AppColors.railBlue, strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh,
                            color: AppColors.railBlue),
                    tooltip: 'Refresh paired devices',
                  ),
                ],
              ),

              const SizedBox(height: 4),

              if (!bt.btEnabled)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Enable Bluetooth to see paired speakers.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                  ),
                )
              else if (bt.isScanning && bt.paired.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.railBlue),
                  ),
                )
              else if (bt.paired.isEmpty)
                _EmptyPairedState()
              else
                _PairedDeviceList(
                  devices: bt.paired,
                  boundAddress: bt.binding?.deviceAddress,
                  onBind: (device) => _bind(context, bt, device),
                ),

              const SizedBox(height: 8),
              // Hint about pairing
              const Text(
                'Don\'t see your speaker? Pair it first via Android Settings → Bluetooth.',
                style: TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),

              const SizedBox(height: 40),
            ],
          );
        },
      ),
    );
  }

  Future<void> _bind(
    BuildContext context,
    BluetoothProvider bt,
    BluetoothDeviceInfo device,
  ) async {
    final customName = _selectedZone == StationZone.custom
        ? (_customZoneName.isNotEmpty ? _customZoneName : 'Custom Zone')
        : null;

    await bt.bind(
      device: device,
      zone: _selectedZone,
      customZoneName: customName,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '✓ ${device.name} bound to ${_selectedZone == StationZone.custom ? customName ?? "Custom Zone" : _selectedZone.displayName}',
        ),
        backgroundColor: AppColors.playGreen.withValues(alpha: 0.9),
      ),
    );
  }
}

// ── Current binding card ────────────────────────────────────────────────────

class _BindingStatusCard extends StatelessWidget {
  final BluetoothProvider bt;
  const _BindingStatusCard({required this.bt});

  @override
  Widget build(BuildContext context) {
    final b = bt.binding!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: bt.isConnected ? AppColors.playGreen : AppColors.priorityHigh,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.link, color: AppColors.railBlueLight, size: 18),
              const SizedBox(width: 8),
              const Text(
                'ACTIVE BINDING',
                style: TextStyle(
                  color: AppColors.railBlueLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              _ConnectedDot(connected: bt.isConnected),
              const SizedBox(width: 6),
              Text(
                bt.isConnected ? 'CONNECTED' : 'NOT CONNECTED',
                style: TextStyle(
                  color: bt.isConnected
                      ? AppColors.playGreen
                      : AppColors.priorityHigh,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(b.zone.icon, color: AppColors.textSecondary, size: 20),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.zoneLabel,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    b.deviceName,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    b.deviceAddress,
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 11,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                side: const BorderSide(color: AppColors.divider),
              ),
              icon: const Icon(Icons.link_off, size: 16),
              label: const Text('Remove Binding'),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    backgroundColor: AppColors.darkSurface,
                    title: const Text('Remove Binding?',
                        style: TextStyle(color: AppColors.textPrimary)),
                    content: const Text(
                      'This device will no longer be associated with a zone or speaker.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Remove',
                            style: TextStyle(color: AppColors.priorityHigh)),
                      ),
                    ],
                  ),
                );
                if (confirmed == true && context.mounted) {
                  context.read<BluetoothProvider>().unbind();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Zone selector ───────────────────────────────────────────────────────────

class _ZoneSelector extends StatelessWidget {
  final StationZone selected;
  final ValueChanged<StationZone> onSelected;

  const _ZoneSelector({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Platform zones
        const Text(
          'PLATFORMS',
          style: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: StationZone.platforms.map((zone) {
            return _ZoneChip(
              zone: zone,
              isSelected: selected == zone,
              onTap: () => onSelected(zone),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        const Text(
          'AREAS',
          style: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: StationZone.areas.map((zone) {
            return _ZoneChip(
              zone: zone,
              isSelected: selected == zone,
              onTap: () => onSelected(zone),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _ZoneChip extends StatelessWidget {
  final StationZone zone;
  final bool isSelected;
  final VoidCallback onTap;

  const _ZoneChip({
    required this.zone,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.railBlueDark
              : AppColors.darkSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.railBlue : AppColors.divider,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              zone.icon,
              size: 15,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              zone.shortName,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.textSecondary,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Paired device list ──────────────────────────────────────────────────────

class _PairedDeviceList extends StatelessWidget {
  final List<BluetoothDeviceInfo> devices;
  final String? boundAddress;
  final void Function(BluetoothDeviceInfo) onBind;

  const _PairedDeviceList({
    required this.devices,
    required this.boundAddress,
    required this.onBind,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: devices.map((device) {
        final isBound = device.address == boundAddress;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.darkSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isBound
                  ? AppColors.playGreen
                  : AppColors.divider,
              width: isBound ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              // BT icon + connection dot
              Stack(
                children: [
                  Icon(
                    Icons.speaker,
                    color: device.isConnected
                        ? AppColors.playGreen
                        : AppColors.textSecondary,
                    size: 32,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: _ConnectedDot(
                        connected: device.isConnected, size: 10),
                  ),
                ],
              ),
              const SizedBox(width: 12),

              // Device info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      device.address,
                      style: const TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                    if (device.isConnected)
                      const Text(
                        'A2DP Connected',
                        style: TextStyle(
                          color: AppColors.playGreen,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),

              // Bind button
              isBound
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.playGreen.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.playGreen),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, color: AppColors.playGreen, size: 14),
                          SizedBox(width: 4),
                          Text(
                            'BOUND',
                            style: TextStyle(
                              color: AppColors.playGreen,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.railBlue,
                        foregroundColor: Colors.white,
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                      onPressed: () => onBind(device),
                      child: const Text('BIND'),
                    ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ── Empty state ─────────────────────────────────────────────────────────────

class _EmptyPairedState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        children: [
          Icon(Icons.bluetooth_searching,
              color: AppColors.textSecondary, size: 48),
          SizedBox(height: 12),
          Text(
            'No paired speakers found',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Pair your Bluetooth speaker in Android Settings first, then tap Refresh.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Small helpers ───────────────────────────────────────────────────────────

class _ConnectedDot extends StatelessWidget {
  final bool connected;
  final double size;
  const _ConnectedDot({required this.connected, this.size = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: connected ? AppColors.playGreen : AppColors.doneGrey,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.railBlue,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }
}

class _WarningBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final bool isError;
  const _WarningBanner({
    required this.icon,
    required this.message,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.priorityHigh : AppColors.priorityMedium;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
