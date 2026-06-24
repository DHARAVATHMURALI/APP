package com.tridemobility.suraksha

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val BT_CHANNEL = "com.surakshavoice/bluetooth"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {

                    "isBluetoothEnabled" -> {
                        val btManager =
                            getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                        result.success(btManager?.adapter?.isEnabled ?: false)
                    }

                    "getBondedDevices" -> {
                        try {
                            val btManager =
                                getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                            val adapter = btManager?.adapter

                            if (adapter == null || !adapter.isEnabled) {
                                result.success(emptyList<Map<String, String>>())
                                return@setMethodCallHandler
                            }

                            val devices = adapter.bondedDevices?.map { device ->
                                mapOf(
                                    "name"    to (device.name ?: "Unknown"),
                                    "address" to device.address
                                )
                            } ?: emptyList()

                            result.success(devices)
                        } catch (e: SecurityException) {
                            result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission is required", null)
                        } catch (e: Exception) {
                            result.error("BT_ERROR", e.message, null)
                        }
                    }

                    "getConnectedA2dpDevices" -> {
                        try {
                            val btManager =
                                getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                            if (btManager == null) {
                                result.success(emptyList<Map<String, String>>())
                                return@setMethodCallHandler
                            }

                            val connected =
                                btManager.getConnectedDevices(BluetoothProfile.A2DP)
                                    .map { device ->
                                        mapOf(
                                            "name"    to (device.name ?: "Unknown"),
                                            "address" to device.address
                                        )
                                    }
                            result.success(connected)
                        } catch (e: SecurityException) {
                            result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission is required", null)
                        } catch (e: Exception) {
                            result.success(emptyList<Map<String, String>>())
                        }
                    }

                    "setPreferredAudioDevice" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
                            result.success(null)
                            return@setMethodCallHandler
                        }

                        val address = call.argument<String>("address")
                        if (address == null) {
                            result.error("INVALID_ARGS", "address is required", null)
                            return@setMethodCallHandler
                        }

                        try {
                            val audioManager =
                                getSystemService(Context.AUDIO_SERVICE) as AudioManager
                            val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                            val target = devices.firstOrNull { device ->
                                device.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP &&
                                        device.address.equals(address, ignoreCase = true)
                            }
                            if (target != null) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    audioManager.setCommunicationDevice(target)
                                } else {
                                    audioManager.startBluetoothSco()
                                }
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "clearPreferredAudioDevice" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val audioManager =
                                    getSystemService(Context.AUDIO_SERVICE) as AudioManager
                                audioManager.clearCommunicationDevice()
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }

                    "setAudioOutputMode" -> {
                        val mode = call.argument<String>("mode") ?: "phone"
                        try {
                            val audioManager =
                                getSystemService(Context.AUDIO_SERVICE) as AudioManager

                            when (mode) {
                                "phone" -> {
                                    if (audioManager.isBluetoothScoOn) {
                                        audioManager.stopBluetoothSco()
                                        audioManager.isBluetoothScoOn = false
                                    }
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                        audioManager.clearCommunicationDevice()
                                    }
                                    audioManager.isSpeakerphoneOn = true
                                    audioManager.mode = AudioManager.MODE_NORMAL
                                    result.success(true)
                                }

                                "aux" -> {
                                    if (audioManager.isBluetoothScoOn) {
                                        audioManager.stopBluetoothSco()
                                        audioManager.isBluetoothScoOn = false
                                    }
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                                        val wired = devices.firstOrNull { d ->
                                            d.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                                            d.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                                            d.type == AudioDeviceInfo.TYPE_USB_HEADSET
                                        }
                                        if (wired != null) {
                                            audioManager.setCommunicationDevice(wired)
                                        } else {
                                            audioManager.clearCommunicationDevice()
                                        }
                                    } else {
                                        audioManager.isSpeakerphoneOn = false
                                    }
                                    audioManager.mode = AudioManager.MODE_NORMAL
                                    result.success(true)
                                }

                                "bluetooth" -> {
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                                        val btDevice = devices.firstOrNull { d ->
                                            d.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP
                                        }
                                        if (btDevice != null) {
                                            audioManager.setCommunicationDevice(btDevice)
                                            result.success(true)
                                        } else {
                                            result.success(false)
                                        }
                                    } else {
                                        audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                                        audioManager.startBluetoothSco()
                                        audioManager.isBluetoothScoOn = true
                                        result.success(true)
                                    }
                                }

                                else -> result.error("INVALID_MODE", "Unknown mode: $mode", null)
                            }
                        } catch (e: Exception) {
                            result.error("AUDIO_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
