import 'dart:typed_data';

/// Pure-Dart PNG metadata stripper that removes all ancillary metadata chunks
/// (e.g., tEXt, zTXt, iTXt, eXIf, tIME, pHYs, iCCP) while preserving critical
/// image chunks (IHDR, PLTE, IDAT, IEND) and tRNS transparency.
///
/// Guarantees zero-EXIF / zero-author-chunk PNG exports for privacy hygiene.
class PngMetadataStripper {
  static const List<int> _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

  static const Set<String> _allowedChunks = {
    'IHDR',
    'PLTE',
    'IDAT',
    'IEND',
    'tRNS',
  };

  /// Returns true if [bytes] begins with a valid 8-byte PNG signature.
  static bool isPng(Uint8List bytes) {
    if (bytes.length < 8) return false;
    for (var i = 0; i < 8; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }

  /// Lists all chunk 4-character types present in [bytes].
  static List<String> listChunkTypes(Uint8List bytes) {
    if (!isPng(bytes)) {
      throw const FormatException('Input bytes are not a valid PNG image.');
    }
    final data = ByteData.sublistView(bytes);
    final chunks = <String>[];
    var offset = 8;
    while (offset + 12 <= bytes.length) {
      final length = data.getUint32(offset, Endian.big);
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      final chunkTotal = 12 + length;
      if (offset + chunkTotal > bytes.length) {
        throw const FormatException('Truncated PNG chunk.');
      }
      chunks.add(type);
      offset += chunkTotal;
      if (type == 'IEND') break;
    }
    return chunks;
  }

  /// Strips all non-essential / metadata chunks from a valid PNG byte buffer.
  static Uint8List strip(Uint8List bytes) {
    if (!isPng(bytes)) {
      throw const FormatException('Input bytes are not a valid PNG image.');
    }
    final data = ByteData.sublistView(bytes);
    final out = BytesBuilder(copy: false)..add(_pngSignature);

    var offset = 8;
    while (offset + 12 <= bytes.length) {
      final length = data.getUint32(offset, Endian.big);
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      final chunkTotal = 12 + length;
      if (offset + chunkTotal > bytes.length) {
        throw const FormatException('Truncated PNG chunk.');
      }
      if (_allowedChunks.contains(type)) {
        out.add(bytes.sublist(offset, offset + chunkTotal));
      }
      offset += chunkTotal;
      if (type == 'IEND') break;
    }
    return out.toBytes();
  }
}
