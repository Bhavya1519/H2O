import 'dart:convert';
import 'dart:typed_data';

/// Parsed metadata and checksum from an ESP-IDF application `.bin` image.
class EspFirmwareImage {
  static const int _espImageMagic = 0xE9;
  static const int _appDescOffset = 0x20;
  static const int _appDescMagic = 0xABCD5432;
  static const int _versionOffset = _appDescOffset + 16;
  static const int _projectNameOffset = _appDescOffset + 48;
  static const int _fieldLength = 32;
  static const int _minImageLength = 0x120;

  final String projectName;
  final String version;
  final Uint8List bytes;
  final int crc32;

  const EspFirmwareImage({
    required this.projectName,
    required this.version,
    required this.bytes,
    required this.crc32,
  });

  int get sizeBytes => bytes.length;

  /// Parses an ESP-IDF `.bin` image, throwing [FormatException] if malformed.
  static EspFirmwareImage parse(Uint8List bytes) {
    if (bytes.length < _minImageLength || bytes[0] != _espImageMagic) {
      throw const FormatException(
        'Invalid ESP-IDF firmware binary header (missing 0xE9 image magic).',
      );
    }

    final bd = ByteData.sublistView(bytes);
    final magic = bd.getUint32(_appDescOffset, Endian.little);
    if (magic != _appDescMagic) {
      throw const FormatException(
        'Invalid ESP-IDF app descriptor (missing 0xABCD5432 magic).',
      );
    }

    final version = _readCString(bytes, _versionOffset, _fieldLength);
    final projectName = _readCString(bytes, _projectNameOffset, _fieldLength);
    if (version.isEmpty) {
      throw const FormatException('Firmware binary contains an empty version.');
    }

    return EspFirmwareImage(
      projectName: projectName.isEmpty ? 'h2o_scale' : projectName,
      version: version,
      bytes: bytes,
      crc32: computeCrc32(bytes),
    );
  }

  /// Attempts to parse an ESP-IDF image, returning `null` if invalid.
  static EspFirmwareImage? tryParse(Uint8List? bytes) {
    if (bytes == null) return null;
    try {
      return parse(bytes);
    } catch (_) {
      return null;
    }
  }

  /// Computes IEEE 802.3 CRC-32 matching `esp_rom_crc32_le(0, buf, len)` in ESP-IDF.
  static int computeCrc32(Uint8List data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc = (crc ^ byte) & 0xFFFFFFFF;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 1) != 0 ? ((crc >>> 1) ^ 0xEDB88320) : (crc >>> 1);
      }
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  /// Normalizes a firmware version tag such as `v1.1.0` -> `1.1.0`.
  static String normalizeVersion(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.startsWith('v') || trimmed.startsWith('V')
        ? trimmed.substring(1)
        : trimmed;
  }

  /// Compares two semantic version strings (`>0` if `a > b`, `0` if equal).
  static int compareVersions(String a, String b) {
    final normA = normalizeVersion(a);
    final normB = normalizeVersion(b);
    if (normA == normB) return 0;

    List<int>? parseParts(String v) {
      final core = v.split(RegExp(r'[-+]')).first;
      final segments = core.split('.');
      if (segments.isEmpty) return null;
      final nums = <int>[];
      for (final seg in segments) {
        final n = int.tryParse(seg);
        if (n == null) return null;
        nums.add(n);
      }
      return nums;
    }

    final partsA = parseParts(normA);
    final partsB = parseParts(normB);
    if (partsA != null && partsB != null) {
      final maxLen =
          partsA.length > partsB.length ? partsA.length : partsB.length;
      for (var i = 0; i < maxLen; i++) {
        final va = i < partsA.length ? partsA[i] : 0;
        final vb = i < partsB.length ? partsB[i] : 0;
        if (va != vb) return va.compareTo(vb);
      }
      return normA.compareTo(normB);
    }
    return normA.compareTo(normB);
  }

  /// Returns `true` when [targetVersion] should be offered as an update over [deviceVersion].
  static bool isUpdateAvailable({
    required String? deviceVersion,
    required String targetVersion,
  }) {
    if (deviceVersion == null || deviceVersion.trim().isEmpty) {
      return true;
    }
    return compareVersions(targetVersion, deviceVersion) > 0;
  }

  static String _readCString(Uint8List bytes, int offset, int maxLen) {
    final end = offset + maxLen;
    var nulIdx = end;
    for (var i = offset; i < end; i++) {
      if (bytes[i] == 0) {
        nulIdx = i;
        break;
      }
    }
    return utf8.decode(bytes.sublist(offset, nulIdx), allowMalformed: true).trim();
  }
}
