// lib/main.dart
// CareBox app – online (Firebase) + offline Bluetooth control

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';

// Timezone for scheduled notifications
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

// Bluetooth & permissions
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

// ---------------- GLOBAL OBJECTS ----------------
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

// currently paired CareBox serial (if any)
String? currentDeviceSerial;

// SharedPreferences key
const String _prefsPairedSerialKey = 'paired_carebox_serial';

// BLE globals
BluetoothDevice? currentBleDevice;
BluetoothCharacteristic? careboxTxChar;

// Replace with your actual UART service/characteristic UUIDs on the Pi
const String UART_SERVICE_UUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E";
const String UART_RX_UUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"; // App writes to Pi here
const String UART_TX_UUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"; // App listens for notifications here


/// Initialize local notifications (mobile-only)
Future<void> initLocalNotifications() async {
  if (kIsWeb) return;

  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );

  await flutterLocalNotificationsPlugin.initialize(initSettings);
}

/// Notification details for CareBox (Android primary)
NotificationDetails buildCareboxNotificationDetails({
  String? title,
  String? body,
}) {
  final android = AndroidNotificationDetails(
    'carebox_channel',
    'CareBox Notifications',
    channelDescription: 'Medicine alerts for CareBox',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.alarm,
    fullScreenIntent: true,
  );

  return NotificationDetails(android: android);
}

/// Simple helper to show a local (immediate) notification
Future<void> showLocalNotification(String title, String body) async {
  if (kIsWeb) return;

  final details = buildCareboxNotificationDetails(title: title, body: body);

  await flutterLocalNotificationsPlugin.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    title,
    body,
    details,
  );
}

// ---------------- BLE COMMAND HELPER ----------------

Future<void> sendBleCommand(String command) async {
  if (kIsWeb) return;
  if (careboxTxChar == null) {
    debugPrint('⚠️ BLE not connected, cannot send: $command');
    return;
  }
  try {
    // Append newline so your Pi can parse by line if desired
    await careboxTxChar!.write(utf8.encode('$command\n'), withoutResponse: false);
    debugPrint('📡 Sent BLE command: $command');
  } catch (e) {
    debugPrint('❌ Error sending BLE command: $e');
  }
}

// ---------------- BACKGROUND MESSAGE HANDLER ----------------
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint("📨 Background message received: ${message.notification?.title}");
}

// ---------------- HEADER WIDGET ----------------
Widget buildHeader(BuildContext context, String screenTitle) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    decoration: BoxDecoration(
      color: Colors.blue.shade700,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.1),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Icon(Icons.medication_liquid, color: Colors.blue.shade200, size: 28),
        Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'CAREBOX',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: Colors.blue.shade200,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(Icons.local_hospital,
                    size: 16, color: Colors.lightBlue.shade100),
                const SizedBox(width: 4),
                Text(
                  screenTitle.toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: Colors.lightBlue.shade100,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ],
        ),
        Icon(Icons.notifications_active, color: Colors.blue.shade200, size: 28),
      ],
    ),
  );
}

// ---------------- MAIN ----------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb) {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Manila'));
  }

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }

    if (!kIsWeb) {
      await initLocalNotifications();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }

    runApp(const CareBoxApp());
  } catch (e) {
    debugPrint('Error initializing app: $e');
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(child: Text('Error initializing app: $e')),
      ),
    ));
  }
}

// ---------------- MAIN APP ----------------
class CareBoxApp extends StatelessWidget {
  const CareBoxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CareBox',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const AppInitializer(),
    );
  }
}

// ---------------- FIXED UTILITIES & MODELS (unchanged from your version except deprecated fixes) ----------------
// (the rest of the code continues the way you have it, with only these consistent fixes applied across the file)

// Result of app initialization (used to know if already paired)
class AppInitResult {
  final bool isPaired;
  final String? serial;

  AppInitResult({required this.isPaired, this.serial});
}

// ---------------- APP INITIALIZER ----------------
class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  late Future<AppInitResult> _initFuture;

  @override
  void initState() {
    super.initState();
    _initFuture = _initializeApp();
  }

  Future<AppInitResult> _initializeApp() async {
    var user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      final cred = await FirebaseAuth.instance.signInAnonymously();
      user = cred.user;
    }

    if (!kIsWeb) {
      final messaging = FirebaseMessaging.instance;
      await messaging.setAutoInitEnabled(true);

      await messaging.requestPermission(alert: true, badge: true, sound: true);

      final token = await messaging.getToken();
      debugPrint("🔑 FCM Token: $token");

      FirebaseMessaging.onMessage.listen((message) {
        showLocalNotification(
          message.notification?.title ?? 'Notification',
          message.notification?.body ?? '',
        );
      });

      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        debugPrint("📲 Notification clicked: ${message.notification?.title}");
      });
    }

    bool isPaired = false;
    String? serial;

    // First try Firestore for a device bound to this anonymous user
    if (user != null) {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('devices')
            .where('boundTo', isEqualTo: user.uid)
            .where('status', isEqualTo: 'bound')
            .limit(1)
            .get();

        if (snap.docs.isNotEmpty) {
          final doc = snap.docs.first;
          serial = doc.id; // serial is the document id
          isPaired = true;
          currentDeviceSerial = serial;
          debugPrint('✅ Found existing CareBox in Firestore: $serial');
        } else {
          debugPrint('ℹ️ No CareBox paired for this user in Firestore.');
        }
      } catch (e) {
        debugPrint('⚠️ Firestore device lookup failed (may be offline): $e');
      }
    }

    // If we didn't find via Firestore, check SharedPreferences saved serial
    if (serial == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString(_prefsPairedSerialKey);
        if (saved != null && saved.isNotEmpty) {
          serial = saved;
          currentDeviceSerial = serial;
          debugPrint('ℹ️ Found saved CareBox serial in SharedPreferences: $serial');
          isPaired = true;
        }
      } catch (e) {
        debugPrint('⚠️ Error reading SharedPreferences: $e');
      }
    }

    return AppInitResult(isPaired: isPaired, serial: serial);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppInitResult>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        } else if (snapshot.hasError) {
          return Scaffold(
            body: Center(child: Text("⚠️ Initialization error: ${snapshot.error}")),
          );
        } else if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: Text('Unknown initialization state')));
        } else {
          final result = snapshot.data!;
          // If device serial available (from Firestore or prefs), go to main app
          if (result.serial != null) {
            currentDeviceSerial = result.serial;
            return const MainMedicineTabs();
          }

          // Only show Pair screen if truly first-time use.
          return const PairDevicePage();
        }
      },
    );
  }
}

// ---------------- DISCONNECT HELPER ----------------
Future<void> disconnectCarebox(BuildContext context) async {
  // Disconnect BLE if connected
  try {
    if (currentBleDevice != null) {
      await currentBleDevice!.disconnect();
      currentBleDevice = null;
      careboxTxChar = null;
      debugPrint('🔌 BLE CareBox disconnected.');
    }
  } catch (e) {
    debugPrint('⚠️ Error disconnecting BLE: $e');
  }

  if (currentDeviceSerial == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No CareBox is currently paired.'),
        backgroundColor: Colors.redAccent,
      ),
    );
    return;
  }

  try {
    final deviceRef =
        FirebaseFirestore.instance.collection('devices').doc(currentDeviceSerial);

    // Attempt to mark device available (best-effort; may fail offline)
    await deviceRef.update({
      'boundTo': null,
      'status': 'available',
      'boundAt': null,
    }).catchError((_) {
      debugPrint('Warning: failed to update device document while disconnecting (offline?).');
    });

    final disconnectedSerial = currentDeviceSerial;
    currentDeviceSerial = null;

    // Remove saved serial from prefs
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsPairedSerialKey);
    } catch (e) {
      debugPrint('⚠️ Error removing paired serial from SharedPreferences: $e');
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('🔌 CareBox $disconnectedSerial disconnected.'),
        backgroundColor: Colors.blueAccent,
      ),
    );

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const PairDevicePage()),
      (route) => false,
    );
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Error disconnecting CareBox: $e'),
        backgroundColor: Colors.redAccent,
      ),
    );
  }
}

// ---------------- PAIR DEVICE PAGE ----------------
class PairDevicePage extends StatefulWidget {
  const PairDevicePage({super.key});

  @override
  State<PairDevicePage> createState() => _PairDevicePageState();
}

class _PairDevicePageState extends State<PairDevicePage> {
  final TextEditingController _serialController = TextEditingController();
  bool _loading = false;
  String? _message;
  String _pairMethod = "serial"; // serial or bluetooth

  StreamSubscription<List<ScanResult>>? _scanSub;

  @override
  void dispose() {
    _serialController.dispose();
    _scanSub?.cancel();
    super.dispose();
  }

  Future<bool> _requestBlePermissions() async {
    final results = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    final allGranted = results.values.every((r) => r.isGranted);
    return allGranted;
  }

  Future<void> _pairViaBluetooth() async {
    if (kIsWeb) {
      setState(() => _message = "❌ Bluetooth is not supported on web.");
      return;
    }

    final granted = await _requestBlePermissions();
    if (!granted) {
      setState(() => _message = "❌ Bluetooth permissions denied.");
      return;
    }

    setState(() {
      _loading = true;
      _message = "🔍 Scanning for CareBox...";
    });

    // Ensure no previous scan or listener
await FlutterBluePlus.stopScan();
_scanSub?.cancel();

_scanSub = FlutterBluePlus.onScanResults.listen((results) async {
  for (final r in results) {
    final device = r.device;
    // Assumption: Device name like "CareBox-1234"
    if (device.name.startsWith('CareBox')) {
      debugPrint('🔍 Found CareBox BLE: ${device.name}');
      _scanSub?.cancel();
      await FlutterBluePlus.stopScan();

      try {
        currentBleDevice = device;
        await device.connect(timeout: const Duration(seconds: 8));

        final services = await device.discoverServices();
        for (var service in services) {
          if (service.uuid.toString().toUpperCase() == UART_SERVICE_UUID) {
            for (var characteristic in service.characteristics) {
              final uuid = characteristic.uuid.toString().toUpperCase();
              if (uuid == UART_RX_UUID) {
                careboxTxChar = characteristic; // Write here
              } else if (uuid == UART_TX_UUID) {
                // Listen for messages the Pi sends
                await characteristic.setNotifyValue(true);
                characteristic.value.listen((value) {
                  debugPrint("📡 Got BLE notify: ${utf8.decode(value)}");
                });
              }
            }
          }
        }


        if (careboxTxChar == null) {
          setState(() {
            _loading = false;
            _message = "❌ CareBox control channel not found.";
          });
          return;
        }

        final name = device.name;
        final serial = name.contains('-') ? name.split('-').last : name;

        currentDeviceSerial = serial;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsPairedSerialKey, serial);

        setState(() {
          _loading = false;
          _message = "✅ Connected to CareBox $serial via Bluetooth.";
        });

        if (!mounted) return;
        await Future.delayed(const Duration(seconds: 1));
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainMedicineTabs()),
        );
      } catch (e) {
        debugPrint('❌ Error connecting CareBox BLE: $e');
        setState(() {
          _loading = false;
          _message = "❌ Error connecting to CareBox: $e";
        });
      }

      return;
    }
  }
});


    await FlutterBluePlus.startScan(
  timeout: const Duration(seconds: 8),
  androidScanMode: AndroidScanMode.lowLatency,
);


    // Fallback if nothing found
      Future.delayed(const Duration(seconds: 9), () async {
  if (!_loading) return;
  await FlutterBluePlus.stopScan(); // Static API call
  _scanSub?.cancel();
  if (mounted) {
    setState(() {
      _loading = false;
      _message = "❌ No CareBox found via Bluetooth.";
    });
  }
});

  }

  Future<void> _pairViaSerial() async {
    final serial = _serialController.text.trim();

    if (serial.isEmpty) {
      setState(() => _message = "❌ Enter a serial number.");
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        setState(() => _message = "❗ Firebase not ready. Try again.");
        return;
      }

      final deviceRef =
          FirebaseFirestore.instance.collection('devices').doc(serial);
      final doc = await deviceRef.get();

      if (!doc.exists) {
        await deviceRef.set({
          'serial': serial,
          'boundTo': user.uid,
          'status': 'bound',
          'boundAt': FieldValue.serverTimestamp(),
        });
        setState(() => _message = "✅ Device registered and paired!");
      } else {
        final data = doc.data();
        final boundTo = data?['boundTo'] as String?;
        final status = data?['status'] as String?;

        if (status == 'bound' && boundTo != user.uid) {
          setState(() => _message = "❌ This device is already paired.");
          return;
        }

        await deviceRef.update({
          'boundTo': user.uid,
          'status': 'bound',
          'boundAt': FieldValue.serverTimestamp(),
        });

        setState(() => _message = "✅ Device successfully paired!");
      }

      currentDeviceSerial = serial;

      // Save to prefs
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsPairedSerialKey, serial);

      if (!mounted) return;
      await Future.delayed(const Duration(milliseconds: 700));
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (context) => const MainMedicineTabs()));
    } catch (e) {
      setState(() => _message = "⚠️ Error pairing device: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pairDevice() async {
    if (_pairMethod == "bluetooth") {
      await _pairViaBluetooth();
    } else {
      await _pairViaSerial();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),

              /// HEADER
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
                color: Colors.blue,
                child: Column(
                  children: const [
                    Text(
                      "Pair Your CareBox",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      "Select how you want to connect to your CareBox:",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              /// DROPDOWN
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _pairMethod,
                    items: const [
                      DropdownMenuItem(
                        value: "serial",
                        child: Row(
                          children: [
                            Icon(Icons.confirmation_number),
                            SizedBox(width: 8),
                            Text("Serial Number (online)"),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: "bluetooth",
                        child: Row(
                          children: [
                            Icon(Icons.bluetooth),
                            SizedBox(width: 8),
                            Text("Bluetooth (offline-capable)"),
                          ],
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _pairMethod = v!),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              /// SERIAL INPUT (only if serial mode selected)
              if (_pairMethod == "serial") ...[
                TextField(
                  controller: _serialController,
                  decoration: const InputDecoration(
                    labelText: "Device Serial Number",
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.tag),
                  ),
                ),
                const SizedBox(height: 20),
              ],

              /// PAIR BUTTON
              ElevatedButton.icon(
                icon: const Icon(Icons.link),
                label: Text(_loading ? "Pairing..." : "Pair Device"),
                onPressed: _loading ? null : _pairDevice,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              /// DISCONNECT BUTTON
              ElevatedButton.icon(
                icon: const Icon(Icons.link_off),
                label: const Text("Disconnect Device"),
                onPressed: currentDeviceSerial == null &&
                        currentBleDevice == null
                    ? null
                    : () => disconnectCarebox(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              /// STATUS MESSAGE
              if (_message != null)
                Center(
                  child: Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _message!.startsWith("✅")
                          ? Colors.green
                          : Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- MODEL ----------------
class MedicineSlot {
  final String id;
  final String name;
  final String type;
  final DateTime scheduledTime;
  final int slotIndex;
  final bool isTaken;
  final bool isDispensed;
  final String status;

  MedicineSlot({
    required this.id,
    required this.name,
    required this.type,
    required this.scheduledTime,
    required this.slotIndex,
    required this.isTaken,
    required this.isDispensed,
    required this.status,
  });

  factory MedicineSlot.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final Timestamp? ts = data['scheduledTime'] as Timestamp?;
    final DateTime schedUtc =
        ts != null ? ts.toDate().toUtc() : DateTime.now().toUtc();

    return MedicineSlot(
      id: doc.id,
      name: (data['name'] ?? 'Unknown').toString(),
      type: (data['type'] ?? 'Unknown').toString(),
      scheduledTime: schedUtc,
      slotIndex: (data['slotIndex'] ?? 0) is int
          ? (data['slotIndex'] as int)
          : int.tryParse((data['slotIndex'] ?? '0').toString()) ?? 0,
      isTaken: (data['isTaken'] ?? false) as bool,
      isDispensed: (data['isDispensed'] ?? false) as bool,
      status: (data['status'] ?? 'pending').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type,
        'scheduledTime': Timestamp.fromDate(scheduledTime.toUtc()),
        'slotIndex': slotIndex,
        'isTaken': isTaken,
        'isDispensed': isDispensed,
        'status': status,
        'timestamp': FieldValue.serverTimestamp(),
      };
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final DateTime timestamp;
  final bool isRead;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.timestamp,
    this.isRead = false,
  });

  factory AppNotification.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final Timestamp? ts = data['timestamp'] as Timestamp?;
    final DateTime time = ts != null ? ts.toDate() : DateTime.now();

    return AppNotification(
      id: doc.id,
      title: (data['title'] ?? 'Notification').toString(),
      body: (data['body'] ?? '').toString(),
      timestamp: time,
      isRead: (data['isRead'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'timestamp': Timestamp.fromDate(timestamp),
        'isRead': isRead,
      };
}

// ---------------- UTIL ----------------
extension DateTimeExtension on DateTime {
  String get formattedDate {
    final local = toLocal();
    return '${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}/${local.year}';
  }

  String get formattedTime {
    final local = toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

// ---------------- IN-APP NOTIFICATION ----------------
void showInAppNotification(BuildContext context, String title, String body) {
  final overlay = Overlay.of(context);
  if (overlay == null) return;

  final overlayEntry = OverlayEntry(
    builder: (context) => Positioned(
      top: 60,
      left: 20,
      right: 20,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade600,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha((0.2 * 255).toInt() ),
                blurRadius: 6,
                offset: const Offset(2, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.notifications_active, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14)),
                    Text(body,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  overlay.insert(overlayEntry);
  Future.delayed(const Duration(seconds: 3)).then((_) {
    overlayEntry.remove();
  });
}

// ---------------- BASE SCREEN ----------------
abstract class BaseMedicineScreen extends StatefulWidget {
  final String title;
  final String collectionName;
  final int slotCount;

  const BaseMedicineScreen({
    super.key,
    required this.title,
    required this.collectionName,
    required this.slotCount,
  });
}

abstract class BaseMedicineScreenState<T extends BaseMedicineScreen>
    extends State<T> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String get userDocId => 'test_user';

  Timer? _timer;
  String? _latestBannerMessage;

  @override
  void initState() {
    super.initState();

    // Timer: checks for pending→released transitions and (for solids) auto-dump after 15 minutes
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final nowUtc = DateTime.now().toUtc();

      try {
        // ---------- 1) pending -> released ----------
        final query = await _firestore
            .collection('carebox_users')
            .doc(userDocId)
            .collection(widget.collectionName)
            .where('status', isEqualTo: 'pending')
            .get();

        for (final doc in query.docs) {
          final data = doc.data();
          final Timestamp? ts = data['scheduledTime'] as Timestamp?;
          if (ts == null) continue;
          final DateTime schedUtc = ts.toDate().toUtc();

          if (nowUtc.isAfter(schedUtc) ||
              nowUtc.isAtSameMomentAs(schedUtc)) {
            await doc.reference.update({
              'status': 'released',
              'isDispensed': true,
              'updatedAt': FieldValue.serverTimestamp(),
            });

            final medName = (data['name'] ?? 'Medicine').toString();
            final type = (data['type'] ?? widget.title).toString();
            final rawSlotIndex = data['slotIndex'];
            int slotIndex = 0;
            if (rawSlotIndex is int) {
              slotIndex = rawSlotIndex;
            } else if (rawSlotIndex != null) {
              slotIndex = int.tryParse(rawSlotIndex.toString()) ?? 0;
            }
            final slotLabel = 'Slot ${slotIndex + 1}';

            // 🔹 Tell hardware to release medication
            await sendBleCommand('OPEN_SLOT:${slotIndex + 1}');

            final notification = AppNotification(
              id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
              title: 'Medicine Released',
              body: '$medName is now available ($type, $slotLabel).',
              timestamp: DateTime.now(),
            );

            await _firestore
                .collection('carebox_users')
                .doc(userDocId)
                .collection('notifications')
                .doc(notification.id)
                .set(notification.toMap());

            if (!mounted) return;

            setState(() {
              _latestBannerMessage =
                  '${notification.title}: ${notification.body}';
            });

            showInAppNotification(
                context, notification.title, notification.body);
            await showLocalNotification(
                notification.title, notification.body);

            Future.delayed(const Duration(seconds: 4)).then((_) {
              if (!mounted) return;
              setState(() => _latestBannerMessage = null);
            });
          }
        }

        // ---------- 2) released -> dumped after 15 minutes (SOLID MEDICINE ONLY) ----------
        if (widget.collectionName == 'solid_schedules') {
          final releasedQuery = await _firestore
              .collection('carebox_users')
              .doc(userDocId)
              .collection(widget.collectionName)
              .where('status', isEqualTo: 'released')
              .where('isTaken', isEqualTo: false)
              .get();

          for (final doc in releasedQuery.docs) {
            final data = doc.data();
            final Timestamp? ts = data['scheduledTime'] as Timestamp?;
            if (ts == null) continue;

            final DateTime schedUtc = ts.toDate().toUtc();
            final int diffMinutes = nowUtc.difference(schedUtc).inMinutes;

            // If 15 minutes already passed and pill still not taken -> auto dump
            if (diffMinutes >= 15) {
              await doc.reference.update({
                'status': 'dumped',
                'isDispensed': false,
                'updatedAt': FieldValue.serverTimestamp(),
              });

              final medName = (data['name'] ?? 'Medicine').toString();
              final type = (data['type'] ?? widget.title).toString();
              final rawSlotIndex = data['slotIndex'];
              int slotIndex = 0;
              if (rawSlotIndex is int) {
                slotIndex = rawSlotIndex;
              } else if (rawSlotIndex != null) {
                slotIndex = int.tryParse(rawSlotIndex.toString()) ?? 0;
              }
              final slotLabel = 'Slot ${slotIndex + 1}';

              // 🔹 Tell hardware to dump the pill
              await sendBleCommand('DUMP_SLOT:${slotIndex + 1}');

              final dumpNotification = AppNotification(
                id: 'notif_dump_${DateTime.now().millisecondsSinceEpoch}',
                title: 'Medicine Dumped',
                body:
                    '$medName was not retrieved within 15 minutes and has been dumped ($type, $slotLabel).',
                timestamp: DateTime.now(),
              );

              await _firestore
                  .collection('carebox_users')
                  .doc(userDocId)
                  .collection('notifications')
                  .doc(dumpNotification.id)
                  .set(dumpNotification.toMap());

              if (!mounted) return;

              setState(() {
                _latestBannerMessage =
                    '${dumpNotification.title}: ${dumpNotification.body}';
              });

              showInAppNotification(
                  context, dumpNotification.title, dumpNotification.body);
              await showLocalNotification(
                  dumpNotification.title, dumpNotification.body);

              Future.delayed(const Duration(seconds: 4)).then((_) {
                if (!mounted) return;
                setState(() => _latestBannerMessage = null);
              });
            }
          }
        }
      } catch (e) {
        debugPrint('Error checking schedules: $e');
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _notificationIdForSlot(int index) {
    final base = widget.collectionName.hashCode & 0x7fffffff;
    return base + index;
  }

  // ---------------- LOCAL REMINDER SCHEDULER -----------------
  Future<void> _scheduleLocalReminderForSlot(
      int index, DateTime localTime, String medicineName, String type) async {
    if (kIsWeb) return;

    final id = _notificationIdForSlot(index);
    final tzTime = tz.TZDateTime.from(localTime, tz.local);
    final slotLabel = 'Slot ${index + 1}';
    final title = 'CareBox: $type – $slotLabel';
    final body = 'It’s time to take $medicineName ($type, $slotLabel).';

    final details =
        buildCareboxNotificationDetails(title: title, body: body);

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tzTime,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: '${widget.collectionName}|$index',
    );
  }

  Future<void> _cancelLocalReminderForSlot(int index) async {
    if (kIsWeb) return;
    final id = _notificationIdForSlot(index);
    await flutterLocalNotificationsPlugin.cancel(id);
  }

  // ---------------- SLOT LOCKING RULE (SEQUENTIAL) -----------------
  bool _isSlotLocked(int index, List<MedicineSlot?> slotsForDisplay) {
    // 🔓 No locking for liquids or injectables
    if (widget.collectionName != 'solid_schedules') return false;

    // 🟢 Slot already has data → always editable
    if (slotsForDisplay[index] != null) return false;

    // Find the first truly empty slot
    final nextEmptyIndex = slotsForDisplay.indexWhere((s) => s == null);

    // 🔓 If this is the FIRST empty slot → allow scheduling
    if (nextEmptyIndex == index) return false;

    // 🔒 Any other empty slot stays locked
    return true;
  }

  // ----------------- Scheduling logic (sequential) -----------------
  Future<void> _scheduleOrEditSlot(
      int index, MedicineSlot? existingSlot) async {
    // Load current slots
    final snapshot = await _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection(widget.collectionName)
        .orderBy('slotIndex')
        .get();

    final allSlots =
        snapshot.docs.map((d) => MedicineSlot.fromFirestore(d)).toList();
    final slotsForDisplay =
        List<MedicineSlot?>.filled(widget.slotCount, null);

    for (var s in allSlots) {
      if (s.slotIndex < widget.slotCount) {
        slotsForDisplay[s.slotIndex] = s;
      }
    }

    final bool creatingNew = existingSlot == null;

    // 🔒 Prevent user from skipping slots (only affects solid_schedules because of _isSlotLocked)
    if (creatingNew && _isSlotLocked(index, slotsForDisplay)) {
      final nextEmptyIndex =
          slotsForDisplay.indexWhere((element) => element == null);
      String message;
      if (nextEmptyIndex == 0) {
        message =
            'Please start with Slot 1 before scheduling other slots.';
      } else {
        message =
            'Please schedule Slot ${nextEmptyIndex + 1} before this slot.';
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Allow editing existing slots
    final initialDate =
        existingSlot?.scheduledTime.toLocal() ?? DateTime.now();

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (pickedDate == null) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (pickedTime == null) return;

    final fullLocal = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    final fullUtc = fullLocal.toUtc();

    // (Optional) ordering validation: can keep or remove (applies to all types)
    MedicineSlot? previousSlot;
    for (final s in allSlots) {
      if (s.slotIndex < index) {
        if (previousSlot == null || s.slotIndex > previousSlot.slotIndex) {
          previousSlot = s;
        }
      }
    }
    if (previousSlot != null &&
        fullUtc.isBefore(previousSlot.scheduledTime)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Invalid: time must be after the previous slot.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    MedicineSlot? nextSlot;
    for (final s in allSlots) {
      if (s.slotIndex > index) {
        if (nextSlot == null || s.slotIndex < nextSlot.slotIndex) {
          nextSlot = s;
        }
      }
    }
    if (nextSlot != null &&
        fullUtc.isAfter(nextSlot.scheduledTime)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Invalid: time must be before the next scheduled slot.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Save the slot
    final docId = 'slot_${index + 1}';
    final docRef = _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection(widget.collectionName)
        .doc(docId);

    final newSlot = MedicineSlot(
      id: docId,
      name: 'Medicine Slot ${index + 1}',
      type: widget.title,
      scheduledTime: fullUtc,
      slotIndex: index,
      isTaken: false,
      isDispensed: false,
      status: 'pending',
    );

    await docRef.set(newSlot.toMap(), SetOptions(merge: true));

    // Local reminder
    await _scheduleLocalReminderForSlot(
        index, fullLocal, newSlot.name, newSlot.type);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✅ Slot ${index + 1} scheduled successfully!'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ----------------- Confirm taken (deletes the slot) -----------------
  Future<void> onConfirmTaken(MedicineSlot slot) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Medication Taken',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
            'Have you taken "${slot.name}"? This will clear the slot after confirmation.',
            style: const TextStyle(fontSize: 15)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('No',
                  style: TextStyle(color: Colors.grey))),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, Confirm',
                  style: TextStyle(color: Colors.green))),
        ],
      ),
    );

    if (confirm != true) return;

    final docRef = _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection(widget.collectionName)
        .doc(slot.id);

    try {
      await docRef.update({
        'isTaken': true,
        'status': 'taken',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // 🔹 Tell hardware that the pill was taken (if you need it)
      await sendBleCommand('TAKEN_SLOT:${slot.slotIndex + 1}');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('You have confirmed taking "${slot.name}".'),
            backgroundColor: Colors.green,
          ),
        );

        // Local notification
        await showLocalNotification('Medicine Taken',
            '${slot.name} (Slot ${slot.slotIndex + 1}) has been taken.');

        // In-app notification (Firestore)
        final takenNotification = AppNotification(
          id: 'notif_taken_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Pill Taken',
          body:
              '${slot.name} from Slot ${slot.slotIndex + 1} was marked as taken.',
          timestamp: DateTime.now(),
        );

        await FirebaseFirestore.instance
            .collection('carebox_users')
            .doc(userDocId)
            .collection('notifications')
            .doc(takenNotification.id)
            .set(takenNotification.toMap());
      }

      // Delete slot document
      await docRef.delete();

      // Cancel its local reminder
      await _cancelLocalReminderForSlot(slot.slotIndex);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Slot cleared and ready for the next schedule.'),
          backgroundColor: Colors.blueAccent,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error finalizing medicine: $e'),
          backgroundColor: Colors.redAccent));
    }
  }

  // ----------------- Cancel slot (user-initiated cancellation) -----------------
  Future<void> _handleCancelSlot(MedicineSlot slot) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Medication?',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
            'Are you sure you want to cancel the schedule for "${slot.name}"?',
            style: const TextStyle(fontSize: 15)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('No',
                  style: TextStyle(color: Colors.grey))),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, Cancel',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _firestore
          .collection('carebox_users')
          .doc(userDocId)
          .collection(widget.collectionName)
          .doc(slot.id)
          .delete();

      await _cancelLocalReminderForSlot(slot.slotIndex);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Medication "${slot.name}" canceled successfully.'),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 2)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to cancel medication: $e'),
          backgroundColor: Colors.redAccent));
    }
  }

  // ----------------- Slot tap handler -----------------
  Future<void> handleSlotTap(int index, MedicineSlot? slot) async {
    // If slot exists and released -> confirm taken
    if (slot != null && slot.status == 'released') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Confirm Medicine Taken"),
          content: Text('Have you taken "${slot.name}"?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("No")),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text("Yes, Confirm")),
          ],
        ),
      );

      if (confirmed == true) {
        await onConfirmTaken(slot);
      }
      return;
    }

    // If slot is empty and locked (only true for solid_schedules) -> show snackbar
    final snapshot = await _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection(widget.collectionName)
        .orderBy('slotIndex')
        .get();

    final allSlots =
        snapshot.docs.map((d) => MedicineSlot.fromFirestore(d)).toList();
    final slotsForDisplay =
        List<MedicineSlot?>.filled(widget.slotCount, null);
    for (var s in allSlots) {
      if (s.slotIndex < widget.slotCount) {
        slotsForDisplay[s.slotIndex] = s;
      }
    }

    if (slot == null && _isSlotLocked(index, slotsForDisplay)) {
      final nextEmptyIndex =
          slotsForDisplay.indexWhere((element) => element == null);
      String message;
      if (nextEmptyIndex == 0) {
        message =
            'Please start with Slot 1 before scheduling other slots.';
      } else {
        message =
            'Please schedule Slot ${nextEmptyIndex + 1} before this slot.';
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    await _scheduleOrEditSlot(index, slot);
  }

  @override
  Widget build(BuildContext context) {
    final stream = _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection(widget.collectionName)
        .orderBy('slotIndex')
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final slots = snapshot.data!.docs
            .map((doc) => MedicineSlot.fromFirestore(doc))
            .toList();
        final slotsForDisplay =
            List<MedicineSlot?>.filled(widget.slotCount, null);
        for (var s in slots) {
          if (s.slotIndex < widget.slotCount) {
            slotsForDisplay[s.slotIndex] = s;
          }
        }

        // Determine locked slots for UI (empty ones only, sequential)
        final Set<int> lockedSlots = {};
        for (var i = 0; i < widget.slotCount; i++) {
          if (_isSlotLocked(i, slotsForDisplay)) lockedSlots.add(i);
        }

        return MedicineScreenLayout(
          title: widget.title,
          slotsForDisplay: slotsForDisplay,
          lockedSlots: lockedSlots,
          onSlotAction: handleSlotTap,
          onCancelSlot: _handleCancelSlot,
          onConfirmTaken: onConfirmTaken,
          notificationMessage: _latestBannerMessage,
          showDisconnect: true,
          onDisconnect: () => disconnectCarebox(context),
        );
      },
    );
  }
}

// ---------------- REUSABLE HEADER ----------------
class AppHeader extends StatelessWidget {
  final String title;
  final double height;
  final IconData? leadingIcon;
  final bool showDisconnect;
  final VoidCallback? onDisconnect;

  const AppHeader({
    super.key,
    required this.title,
    this.height = 80,
    this.leadingIcon,
    this.showDisconnect = false,
    this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [Colors.blue.shade700, Colors.blue.shade500],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 8,
              offset: const Offset(0, 4))
        ],
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, color: Colors.white, size: 28),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5),
            ),
          ),
          if (showDisconnect &&
              (currentDeviceSerial != null || currentBleDevice != null))
            IconButton(
                icon: const Icon(Icons.power_settings_new,
                    color: Colors.white),
                tooltip: 'Disconnect CareBox',
                onPressed: onDisconnect),
        ],
      ),
    );
  }
}

// ---------------- MEDICINE SCREEN LAYOUT ----------------
class MedicineScreenLayout extends StatelessWidget {
  final String title;
  final List<MedicineSlot?> slotsForDisplay;
  final Set<int> lockedSlots;
  final Function(int, MedicineSlot?) onSlotAction;
  final Function(MedicineSlot) onCancelSlot;
  final Function(MedicineSlot) onConfirmTaken;
  final String? notificationMessage;
  final bool showDisconnect;
  final VoidCallback? onDisconnect;

  const MedicineScreenLayout({
    super.key,
    required this.title,
    required this.slotsForDisplay,
    required this.lockedSlots,
    required this.onSlotAction,
    required this.onCancelSlot,
    required this.onConfirmTaken,
    this.notificationMessage,
    this.showDisconnect = false,
    this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final screenWidth = size.width;

    final baseFontSize =
        screenWidth < 400 ? 12.0 : screenWidth < 600 ? 14.0 : 16.0;

    return Scaffold(
      backgroundColor: Colors.blue.shade50,
      body: SafeArea(
        child: Column(
          children: [
            // Notification Banner
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: notificationMessage != null
                  ? NotificationBanner(message: notificationMessage!)
                  : const SizedBox.shrink(),
            ),

            // Header
            AppHeader(
                title: title,
                leadingIcon: Icons.medication,
                showDisconnect: showDisconnect,
                onDisconnect: onDisconnect),

            const SizedBox(height: 16),

            // Grid of Slots
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  int crossAxisCount;
                  if (constraints.maxWidth < 400) {
                    crossAxisCount = 2;
                  } else if (constraints.maxWidth < 700) {
                    crossAxisCount = 3;
                  } else if (constraints.maxWidth < 1000) {
                    crossAxisCount = 4;
                  } else {
                    crossAxisCount = 5;
                  }

                  return GridView.builder(
                    padding: EdgeInsets.symmetric(
                        horizontal: screenWidth * 0.04,
                        vertical: screenWidth * 0.03),
                    itemCount: slotsForDisplay.length,
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.6),
                    itemBuilder: (context, index) {
                      final slot = slotsForDisplay[index];
                      final isActive = slot != null;
                      final label = isActive ? slot!.name : '+';

                      Color borderColor;
                      Color textColor;
                      Color fillColor;
                      String statusText;

                      if (!isActive) {
                        // empty slot
                        if (lockedSlots.contains(index)) {
                          // Locked empty slot — greyed out
                          borderColor = Colors.grey.shade400;
                          fillColor = Colors.grey.shade100;
                          textColor = Colors.grey.shade500;
                          statusText = 'LOCKED';
                        } else {
                          borderColor = Colors.blue.shade300;
                          fillColor = Colors.white;
                          textColor = Colors.blue.shade400;
                          statusText = '';
                        }
                      } else {
                        switch (slot!.status) {
                          case 'released':
                            borderColor = Colors.green.shade600;
                            fillColor = Colors.green.shade50;
                            textColor = Colors.green.shade700;
                            statusText = 'RELEASED';
                            break;
                          case 'taken':
                            borderColor = Colors.grey.shade600;
                            fillColor = Colors.grey.shade200;
                            textColor = Colors.grey.shade700;
                            statusText = 'TAKEN';
                            break;
                          case 'dumped':
                            borderColor = Colors.red.shade400;
                            fillColor = Colors.red.shade50;
                            textColor = Colors.red.shade700;
                            statusText = 'DUMPED';
                            break;
                          default:
                            borderColor = Colors.orange.shade400;
                            fillColor = Colors.orange.shade50;
                            textColor = Colors.orange.shade800;
                            statusText = 'PENDING';
                        }
                      }

                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: fillColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 2),
                          boxShadow: [
                            BoxShadow(
                                color: borderColor.withOpacity(0.2),
                                blurRadius: 6,
                                offset: const Offset(2, 3))
                          ],
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => onSlotAction(index, slot),
                          child: isActive
                              ? Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.center,
                                  children: [
                                    Column(
                                      children: [
                                        Text('SLOT ${index + 1}',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Colors.black54,
                                                fontSize: baseFontSize)),
                                        const SizedBox(height: 6),
                                        Text(label,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: baseFontSize + 2,
                                                color: textColor)),
                                        const SizedBox(height: 6),
                                        Text(
                                            slot.scheduledTime
                                                .toLocal()
                                                .formattedTime,
                                            style: TextStyle(
                                                fontSize: baseFontSize - 1,
                                                color: Colors.black54)),
                                        Text(
                                            slot.scheduledTime
                                                .toLocal()
                                                .formattedDate,
                                            style: TextStyle(
                                                fontSize: baseFontSize - 2,
                                                color: Colors.black45)),
                                        const SizedBox(height: 6),
                                        Text(statusText,
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: baseFontSize - 2,
                                                color: textColor)),
                                      ],
                                    ),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 36,
                                      child: slot.status == 'released'
                                          ? ElevatedButton.icon(
                                              onPressed: () =>
                                                  onConfirmTaken(slot),
                                              icon: const Icon(
                                                  Icons.check_circle,
                                                  size: 16),
                                              label: Text('Confirm',
                                                  style: TextStyle(
                                                      fontSize:
                                                          baseFontSize)),
                                              style: ElevatedButton
                                                  .styleFrom(
                                                backgroundColor:
                                                    Colors.green.shade600,
                                                foregroundColor:
                                                    Colors.white,
                                                padding:
                                                    const EdgeInsets
                                                        .symmetric(
                                                        vertical: 6),
                                              ),
                                            )
                                          : OutlinedButton.icon(
                                              onPressed: () =>
                                                  onCancelSlot(slot),
                                              icon: const Icon(Icons.cancel,
                                                  size: 16),
                                              label: Text('Cancel',
                                                  style: TextStyle(
                                                      fontSize:
                                                          baseFontSize)),
                                              style:
                                                  OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    Colors.red.shade600,
                                                side: BorderSide(
                                                    color: Colors
                                                        .red.shade400),
                                                padding:
                                                    const EdgeInsets
                                                        .symmetric(
                                                        vertical: 6),
                                              ),
                                            ),
                                    ),
                                  ],
                                )
                              : Stack(
                                  children: [
                                    Center(
                                      child: SizedBox(
                                        height: 80,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text('SLOT ${index + 1}',
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold,
                                                    color: Colors.black54,
                                                    fontSize:
                                                        baseFontSize)),
                                            const SizedBox(height: 6),
                                            Text(label,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700,
                                                    fontSize:
                                                        baseFontSize + 2,
                                                    color: textColor)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (lockedSlots.contains(index))
                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Tooltip(
                                          message:
                                              'Locked — schedule the next required slot first',
                                          child: Container(
                                            padding:
                                                const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                                color: Colors
                                                    .grey.shade200,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        10)),
                                            child: const Icon(Icons.lock,
                                                size: 18,
                                                color: Colors.grey),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- NOTIFICATIONS SCREEN ----------------
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String get userDocId => 'test_user'; // Force using test_user for consistency

  Future<void> _deleteNotification(AppNotification notification) async {
    await _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection('notifications')
        .doc(notification.id)
        .delete();
  }

  @override
  Widget build(BuildContext context) {
    final stream = _firestore
        .collection('carebox_users')
        .doc(userDocId)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots();

    return SafeArea(
      child: Column(
        children: [
          AppHeader(
              title: 'Notifications',
              leadingIcon: Icons.notifications,
              showDisconnect: true,
              onDisconnect: () => disconnectCarebox(context)),
          const SizedBox(height: 16),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: stream,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final notifications = snapshot.data!.docs
                    .map((doc) => AppNotification.fromFirestore(doc))
                    .toList();

                if (notifications.isEmpty) {
                  return const Center(child: Text('No notifications yet.'));
                }

                return ListView.builder(
                  itemCount: notifications.length,
                  itemBuilder: (context, index) {
                    final notification = notifications[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text(
                              notification.title,
                              style: TextStyle(
                                fontWeight: notification.isRead ? FontWeight.normal : FontWeight.bold,
                                color: notification.title.toLowerCase().contains('dumped')
                                    ? Colors.red.shade700
                                    : null,
                              ),
                            ),
                        subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(notification.body),
                              Text(
                                '${notification.timestamp.toLocal().formattedDate} ${notification.timestamp.toLocal().formattedTime}',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ]),
                        trailing: IconButton(
                            icon: const Icon(Icons.delete,
                                color: Colors.red),
                            onPressed: () =>
                                _deleteNotification(notification)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- NOTIFICATION BANNER ----------------
class NotificationBanner extends StatefulWidget {
  final String message;
  final Color color;
  const NotificationBanner(
      {super.key, required this.message, this.color = Colors.green});

  @override
  State<NotificationBanner> createState() => _NotificationBannerState();
}

class _NotificationBannerState extends State<NotificationBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400))
      ..forward();
    _offset = Tween(begin: const Offset(0, -1), end: Offset.zero)
        .animate(
            CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offset,
      child: Container(
        margin:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 6,
                  offset: const Offset(0, 3))
            ]),
        child: Row(
          children: [
            const Icon(Icons.notifications_active, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
                child: Text(widget.message,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600))),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

// ---------------- TABS ----------------
class MainMedicineTabs extends StatefulWidget {
  const MainMedicineTabs({super.key});

  @override
  State<MainMedicineTabs> createState() => _MainMedicineTabsState();
}

class _MainMedicineTabsState extends State<MainMedicineTabs> {
  int _currentTab = 0;

  late final List<Widget> _screens = [
    const SolidMedicineScreen(),
    const LiquidScreen(),
    const InjectableScreen(),
    const NotificationsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentTab, children: _screens),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentTab,
        onTap: (index) => setState(() => _currentTab = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.black54,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.medication_outlined), label: 'Solid'),
          BottomNavigationBarItem(
              icon: Icon(Icons.local_hospital), label: 'Liquid'),
          BottomNavigationBarItem(
              icon: Icon(Icons.vaccines), label: 'Inject'),
          BottomNavigationBarItem(
              icon: Icon(Icons.notifications), label: 'Alerts'),
        ],
      ),
    );
  }
}

// ---------------- MEDICINE SCREENS ----------------
class SolidMedicineScreen extends BaseMedicineScreen {
  const SolidMedicineScreen({super.key})
      : super(
            title: 'Solid Medicine',
            collectionName: 'solid_schedules',
            slotCount: 24);

  @override
  State<SolidMedicineScreen> createState() =>
      _SolidMedicineScreenState();
}

class _SolidMedicineScreenState
    extends BaseMedicineScreenState<SolidMedicineScreen> {}

class LiquidScreen extends BaseMedicineScreen {
  const LiquidScreen({super.key})
      : super(
            title: 'Liquid Medicine',
            collectionName: 'liquid_schedules',
            slotCount: 12);

  @override
  State<LiquidScreen> createState() => _LiquidScreenState();
}

class _LiquidScreenState
    extends BaseMedicineScreenState<LiquidScreen> {}

class InjectableScreen extends BaseMedicineScreen {
  const InjectableScreen({super.key})
      : super(
            title: 'Injectable',
            collectionName: 'injectable_schedules',
            slotCount: 4);

  @override
  State<InjectableScreen> createState() =>
      _InjectableScreenState();
}

class _InjectableScreenState
    extends BaseMedicineScreenState<InjectableScreen> {}
