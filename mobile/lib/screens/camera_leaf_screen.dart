import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../leaf_ncnn/jpeg_to_rgba.dart';
import '../leaf_ncnn/leaf_ncnn_ffi.dart';
import '../services/cam_crypto.dart';
import '../services/cam_stream_service.dart';
import '../services/mqtt_service.dart';
import '../theme/app_theme.dart';

class CameraLeafScreen extends StatefulWidget {
  const CameraLeafScreen({super.key});

  @override
  State<CameraLeafScreen> createState() => _CameraLeafScreenState();
}

class _CameraLeafScreenState extends State<CameraLeafScreen> {
  LeafResult? _result;
  String? _aiError;
  bool _aiReady = false;
  bool _busy = false;
  int _lastInferFrame = -1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _bootstrapAi();
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      _maybeInfer();
    });
  }

  Future<void> _bootstrapAi() async {
    try {
      await LeafNcnn.instance.ensureLoaded();
      if (mounted) setState(() => _aiReady = true);
    } catch (e) {
      if (mounted) setState(() => _aiError = e.toString());
    }
  }

  Future<void> _maybeInfer() async {
    if (!_aiReady || _busy) return;
    final cam = context.read<CamStreamService>();
    if (!cam.hasFrame) return;
    if (cam.framesReceived == _lastInferFrame) return;
    _lastInferFrame = cam.framesReceived;
    _busy = true;
    try {
      final jpeg = cam.jpeg!;
      final converted = jpegToRgba(jpeg);
      if (converted == null) {
        setState(() => _aiError = 'Không giải mã JPEG');
        return;
      }
      final res = LeafNcnn.instance.classify(
        converted.rgba,
        converted.width,
        converted.height,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _aiError = res == null ? LeafNcnn.instance.lastError : null;
      });
    } catch (e) {
      if (mounted) setState(() => _aiError = e.toString());
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mqtt = context.watch<MqttService>();
    final cam = context.watch<CamStreamService>();
    final timeFmt = DateFormat('HH:mm:ss');

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Camera & Lá'),
        actions: [
          IconButton(
            tooltip: 'Cấu hình AES',
            onPressed: () => _showAesDialog(context, cam),
            icon: const Icon(Icons.vpn_key_outlined),
          ),
          IconButton(
            tooltip: 'Chụp 1 frame',
            onPressed: mqtt.isConnected ? cam.snap : null,
            icon: const Icon(Icons.camera_alt_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(mqtt.isConnected ? 'MQTT OK' : 'MQTT mất', mqtt.isConnected),
              _chip(cam.camOnline ? 'CAM online' : 'CAM offline', cam.camOnline),
              _chip(cam.streamOn ? 'Stream ON' : 'Stream OFF', cam.streamOn),
              _chip(_aiReady ? 'AI sẵn sàng' : 'AI…', _aiReady),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Stream liên tục'),
            subtitle: Text(
              'tele/${mqtt.chipId}_cam/frame · Chip ${mqtt.chipId}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            value: cam.streamOn,
            activeTrackColor: AppColors.mint,
            onChanged: mqtt.isConnected ? cam.setStream : null,
          ),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio:
                cam.width > 0 && cam.height > 0 ? cam.width / cam.height : 4 / 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0B1610),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: cam.hasFrame
                    ? Image.memory(
                        cam.jpeg!,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            mqtt.isConnected
                                ? 'Chờ stream ESP32-CAM\n'
                                    '(Chip ID = ${mqtt.chipId}, SoftAP ESP32-CAM-MQTT)'
                                : 'Chưa kết nối MQTT',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF9BB5A4),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (cam.error != null)
            Text(cam.error!,
                style: const TextStyle(color: AppColors.alert, fontSize: 13)),
          if (cam.hasFrame)
            Text(
              '${cam.width}×${cam.height} · frame #${cam.framesReceived}'
              '${cam.lastFrameAt != null ? ' · ${timeFmt.format(cam.lastFrameAt!)}' : ''}',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          const SizedBox(height: 16),
          _AiCard(result: _result, error: _aiError, ready: _aiReady),
          const SizedBox(height: 12),
          Text(
            'Firmware SoftAP ESP32-CAM-MQTT · broker mqtt.duynguyen.io.vn\n'
            'AES mặc định: SmartFarmCamKey! · AI: ncnn PlantVillage MobileNetV2',
            style: TextStyle(
              color: AppColors.muted.withValues(alpha: 0.9),
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE2F3E8) : const Color(0xFFF3E4E2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: ok ? AppColors.leaf : AppColors.alert,
        ),
      ),
    );
  }

  Future<void> _showAesDialog(
      BuildContext context, CamStreamService cam) async {
    final ctrl = TextEditingController(text: cam.aesKeyHex);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khóa AES-128'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Hex 32 ký tự',
            hintText: CamCrypto.defaultKeyHex,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
            LengthLimitingTextInputFormatter(32),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
            onPressed: () async {
              await cam.setAesKeyHex(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu khóa AES')),
      );
    }
  }
}

class _AiCard extends StatelessWidget {
  const _AiCard({
    required this.result,
    required this.error,
    required this.ready,
  });

  final LeafResult? result;
  final String? error;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final isGreen = result?.label == 'green';
    final color = result == null
        ? AppColors.muted
        : (isGreen ? AppColors.leaf : AppColors.alert);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nhận diện lá (on-device ncnn)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (!ready && error == null)
            const Text('Đang tải model…',
                style: TextStyle(color: AppColors.muted)),
          if (error != null)
            Text(error!,
                style: const TextStyle(color: AppColors.alert, fontSize: 13)),
          if (result != null) ...[
            Text(
              result!.viLabel,
              style: TextStyle(
                color: color,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Xanh ${(result!.greenScore * 100).toStringAsFixed(1)}% · '
              'Vàng ${(result!.yellowScore * 100).toStringAsFixed(1)}%',
              style: const TextStyle(color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
