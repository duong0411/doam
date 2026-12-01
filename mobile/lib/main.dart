import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'services/cam_stream_service.dart';
import 'services/mqtt_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  final mqtt = MqttService();
  final cam = CamStreamService();
  await mqtt.loadChipId();
  await cam.load();
  mqtt.attachCam(cam);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: mqtt),
        ChangeNotifierProvider.value(value: cam),
      ],
      child: const SmartFarm8266App(),
    ),
  );
}

class SmartFarm8266App extends StatelessWidget {
  const SmartFarm8266App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartFarm Đất + Lá',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const _Bootstrap(),
    );
  }
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MqttService>().connect();
    });
  }

  @override
  Widget build(BuildContext context) => const HomeShell();
}
