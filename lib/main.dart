import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeService();
  runApp(const MyApp());
}

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
      notificationChannelId: 'audio_playback_channel',
      initialNotificationTitle: '🎵 Audio Player',
      initialNotificationContent: 'Initializing...',
      foregroundServiceNotificationId: 888,
      foregroundServiceTypes: [AndroidForegroundType.mediaPlayback],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: onStart,
      onBackground: (service) => true,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  log('FLUTTER BACKGROUND SERVICE: ${DateTime.now()}');

  // Initialize notification channel for Android
  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((event) {
      service.setAsForegroundService();
    });

    service.on('setAsBackground').listen((event) {
      service.setAsBackgroundService();
    });
  }

  final player = AudioPlayer();

  // Listen for stop command
  service.on('stopService').listen((event) async {
    log('Stopping audio service...');
    await player.stop();
    await player.dispose();
    service.stopSelf();
  });

  try {
    // Try multiple asset paths
    String audioPath = 'assets/sounds/music.mp3';
    await player.setAsset(audioPath);

    log('Audio loaded successfully');

    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: '🎵 Now Playing',
        content: 'music.mp3',
      );
    }

    await player.play();
    log('Audio playback started');

    player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        log('Playback completed');
        player.dispose();
        service.stopSelf();
      }
    });

  } catch (e) {
    log('Error: $e');
    await player.dispose();
    service.stopSelf();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TP3 - Audio Service',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _serviceStarted = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _checkServiceStatus();
  }

  void _checkServiceStatus() {
    final service = FlutterBackgroundService();
    service.isRunning().then((isRunning) {
      if (mounted) {
        setState(() {
          _serviceStarted = isRunning;
        });
      }
    });
  }

  Future<void> _startService() async {
    setState(() => _isLoading = true);

    // Request notification permission
    final notificationStatus = await Permission.notification.request();

    if (!notificationStatus.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notification permission required for background audio!')),
        );
      }
      setState(() => _isLoading = false);
      return;
    }

    // For Android 13+, also request media permissions if needed
    if (await Permission.storage.isDenied) {
      await Permission.storage.request();
    }

    final service = FlutterBackgroundService();
    var isRunning = await service.isRunning();

    if (!isRunning) {
      await service.startService();
      isRunning = await service.isRunning();
    }

    setState(() {
      _serviceStarted = isRunning;
      _isLoading = false;
    });

    if (mounted && _serviceStarted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio service started! Check notification bar')),
      );
    }
  }

  Future<void> _stopService() async {
    setState(() => _isLoading = true);

    final service = FlutterBackgroundService();

    // Send stop command to the background service
    service.invoke('stopService');

    // Wait a bit for the service to stop properly
    await Future.delayed(const Duration(milliseconds: 1000));

    // Check if service is still running
    bool isRunning = await service.isRunning();

    if (mounted) {
      setState(() {
        _serviceStarted = isRunning;
        _isLoading = false;
      });
    }

    if (mounted && !isRunning) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio service stopped!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audio Background Service'),
        elevation: 0,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _serviceStarted ? Icons.music_note : Icons.music_off,
                size: 100,
                color: _serviceStarted ? Colors.green : Colors.grey,
              ),
              const SizedBox(height: 30),
              Text(
                _serviceStarted
                    ? '🎵 Audio is playing in background!'
                    : 'Ready to play audio',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              if (_serviceStarted)
                const Text(
                  'Check your notification bar ⬆️',
                  style: TextStyle(color: Colors.grey, fontSize: 14),
                ),
              const SizedBox(height: 40),
              if (_isLoading)
                const CircularProgressIndicator()
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!_serviceStarted)
                      ElevatedButton.icon(
                        onPressed: _startService,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start Audio Service'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        ),
                      ),
                    if (_serviceStarted)
                      ElevatedButton.icon(
                        onPressed: _stopService,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop Service'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}