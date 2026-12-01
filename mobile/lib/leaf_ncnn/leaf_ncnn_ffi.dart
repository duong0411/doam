import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef _InitNative = Int32 Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _InitDart = int Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _ClassifyNative = Int32 Function(
    Pointer<Uint8>, Int32, Int32, Pointer<Float>);
typedef _ClassifyDart = int Function(
    Pointer<Uint8>, int, int, Pointer<Float>);

typedef _ReleaseNative = Void Function();
typedef _ReleaseDart = void Function();

typedef _InputSizeNative = Int32 Function();
typedef _InputSizeDart = int Function();

class LeafResult {
  LeafResult({
    required this.label,
    required this.greenScore,
    required this.yellowScore,
    required this.classIndex,
  });

  /// `green` or `yellow`
  final String label;
  final double greenScore;
  final double yellowScore;
  final int classIndex;

  String get viLabel =>
      label == 'green' ? 'Xanh (khỏe)' : 'Vàng / bệnh';
}

class LeafNcnn {
  LeafNcnn._();
  static final LeafNcnn instance = LeafNcnn._();

  DynamicLibrary? _lib;
  _InitDart? _init;
  _ClassifyDart? _classify;
  _ReleaseDart? _release;
  _InputSizeDart? _inputSize;
  bool ready = false;
  String? lastError;

  Future<void> ensureLoaded() async {
    if (ready) return;
    try {
      _lib = _openLib();
      _init = _lib!.lookupFunction<_InitNative, _InitDart>('leaf_ncnn_init');
      _classify =
          _lib!.lookupFunction<_ClassifyNative, _ClassifyDart>('leaf_ncnn_classify');
      _release =
          _lib!.lookupFunction<_ReleaseNative, _ReleaseDart>('leaf_ncnn_release');
      _inputSize = _lib!
          .lookupFunction<_InputSizeNative, _InputSizeDart>('leaf_ncnn_input_size');
    } catch (e) {
      lastError =
          'Không mở được leaf_ncnn ($e). Cần build APK/IPA có native plugin.';
      throw StateError(lastError!);
    }

    final dir = await _prepareModels();
    final param = p.join(dir, 'leaf_health.param');
    final bin = p.join(dir, 'leaf_health.bin');
    final a = param.toNativeUtf8();
    final b = bin.toNativeUtf8();
    try {
      final code = _init!(a, b);
      if (code != 0) {
        lastError = 'leaf_ncnn_init failed: $code';
        throw StateError(lastError!);
      }
      ready = true;
      lastError = null;
      debugPrint('[LeafNcnn] ready input=${_inputSize?.call()}');
    } finally {
      calloc.free(a);
      calloc.free(b);
    }
  }

  DynamicLibrary _openLib() {
    if (Platform.isAndroid) return DynamicLibrary.open('libleaf_ncnn.so');
    if (Platform.isIOS) return DynamicLibrary.process();
    if (Platform.isWindows) return DynamicLibrary.open('leaf_ncnn.dll');
    if (Platform.isMacOS) return DynamicLibrary.open('libleaf_ncnn.dylib');
    throw UnsupportedError('Unsupported platform');
  }

  Future<String> _prepareModels() async {
    final docs = await getApplicationSupportDirectory();
    final out = Directory(p.join(docs.path, 'leaf_ncnn_models_v1'));
    if (!out.existsSync()) out.createSync(recursive: true);
    const files = ['leaf_health.param', 'leaf_health.bin', 'leaf_labels.json'];
    for (final f in files) {
      final dest = File(p.join(out.path, f));
      final data = await rootBundle.load('assets/models/$f');
      final bytes = data.buffer.asUint8List();
      if (dest.existsSync() && dest.lengthSync() == bytes.length) continue;
      await dest.writeAsBytes(bytes, flush: true);
    }
    return out.path;
  }

  /// RGBA8888 → green/yellow
  LeafResult? classify(Uint8List rgba, int width, int height) {
    if (!ready || _classify == null) return null;
    final img = calloc<Uint8>(rgba.length);
    final scores = calloc<Float>(2);
    try {
      img.asTypedList(rgba.length).setAll(0, rgba);
      final idx = _classify!(img, width, height, scores);
      if (idx < 0) {
        lastError = 'classify error $idx';
        return null;
      }
      final green = scores[0];
      final yellow = scores[1];
      return LeafResult(
        label: idx == 0 ? 'green' : 'yellow',
        greenScore: green,
        yellowScore: yellow,
        classIndex: idx,
      );
    } finally {
      calloc.free(img);
      calloc.free(scores);
    }
  }

  void dispose() {
    _release?.call();
    ready = false;
  }
}
