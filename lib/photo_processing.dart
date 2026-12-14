import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

class PhotoSource {
  const PhotoSource(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;

  static const maxInputBytes = 32 * 1024 * 1024;

  factory PhotoSource.saved(Uint8List bytes) {
    final info = img.JpegDecoder().startDecode(bytes);
    if (info == null) throw const FormatException('Photo d’origine illisible.');
    return PhotoSource(bytes, info.width, info.height);
  }

  static Future<PhotoSource> read(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxInputBytes) {
      throw const FormatException('Image vide ou trop volumineuse.');
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final scale = math.min(
          1.0,
          1600 / math.max(descriptor.width, descriptor.height),
        );
        final codec = await descriptor.instantiateCodec(
          targetWidth: math.max(1, (descriptor.width * scale).round()),
          targetHeight: math.max(1, (descriptor.height * scale).round()),
        );
        try {
          final frame = await codec.getNextFrame();
          final image = frame.image;
          try {
            final pixels = await image.toByteData(
              format: ui.ImageByteFormat.rawStraightRgba,
            );
            if (pixels == null) throw const FormatException('Image illisible.');
            final jpeg = await compute(_encodeSource, (
              pixels.buffer,
              image.width,
              image.height,
            ));
            return PhotoSource(jpeg, image.width, image.height);
          } finally {
            image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  Future<PreparedPhoto> crop(int left, int top, int side) async {
    final (photo, thumbnail) = await compute(_crop, (bytes, left, top, side));
    return PreparedPhoto(bytes, photo, thumbnail);
  }
}

class PreparedPhoto {
  const PreparedPhoto(this.original, this.image, this.thumbnail);

  final Uint8List original;
  final Uint8List image;
  final Uint8List thumbnail;
}

Uint8List _encodeSource((ByteBuffer, int, int) request) {
  final (pixels, width, height) = request;
  final source = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels,
    order: img.ChannelOrder.rgba,
  );
  final white = img.Image(width: width, height: height);
  img.fill(white, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(white, source);
  return img.encodeJpg(white, quality: 86);
}

(Uint8List, Uint8List) _crop((Uint8List, int, int, int) request) {
  final (bytes, left, top, side) = request;
  final source = img.decodeJpg(bytes)!;
  final square = img.copyCrop(
    source,
    x: left,
    y: top,
    width: side,
    height: side,
  );
  img.Image resize(int limit) => square.width <= limit
      ? square
      : img.copyResize(
          square,
          width: limit,
          interpolation: img.Interpolation.average,
        );
  return (
    img.encodeJpg(resize(960), quality: 86),
    img.encodeJpg(resize(320), quality: 80),
  );
}
