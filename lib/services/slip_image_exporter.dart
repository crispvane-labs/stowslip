import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'png_metadata_stripper.dart';

/// Captures an EmergencySlipCard RepaintBoundary at high DPI and strips all
/// PNG metadata chunks before export.
class SlipImageExporter {
  static Future<Uint8List> captureZeroExifPng(
    GlobalKey boundaryKey, {
    double pixelRatio = 3.0,
  }) async {
    final context = boundaryKey.currentContext;
    if (context == null) {
      throw StateError('Slip preview is not ready to export yet.');
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('Unable to locate slip render boundary.');
    }
    final ui.Image image = await renderObject.toImage(pixelRatio: pixelRatio);
    try {
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (byteData == null) {
        throw StateError('Failed to encode slip image to PNG.');
      }
      return PngMetadataStripper.strip(byteData.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }
}
