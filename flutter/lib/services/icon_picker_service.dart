import 'dart:convert';
import 'package:flutter/material.dart';

const _maxBytes = 128 * 1024;
const _allowedMimes = <String>{
  'image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/svg+xml',
};

class IconPickResult {
  final String mimeType;
  final String base64Data;
  final int bytes;

  const IconPickResult({required this.mimeType, required this.base64Data, required this.bytes});

  String get dataUri => 'data:$mimeType;base64,$base64Data';
}

class IconPickerService {
  static String? detectMime(List<int> bytes, String path) {
    if (bytes.length >= 2) {
      if (bytes[0] == 0x89 && bytes[1] == 0x50) return 'image/png';
      if (bytes[0] == 0xff && bytes[1] == 0xd8) return 'image/jpeg';
      if (bytes.length >= 3 && bytes[0] == 0x47 && bytes[1] == 0x49) return 'image/gif';
      if (bytes.length >= 5 && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[4] == 0x57) return 'image/webp';
    }
    final ext = path.split('.').last.toLowerCase();
    if (ext == 'svg') return 'image/svg+xml';
    if (ext == 'png') return 'image/png';
    if (ext == 'jpg' || ext == 'jpeg') return 'image/jpeg';
    if (ext == 'gif') return 'image/gif';
    if (ext == 'webp') return 'image/webp';
    return null;
  }

  static IconPickResult? fromBytes(String path, List<int> bytes) {
    final mime = detectMime(bytes, path);
    if (mime == null || !_allowedMimes.contains(mime)) return null;
    if (bytes.length > _maxBytes) return null;
    return IconPickResult(
      mimeType: mime,
      base64Data: base64Encode(bytes),
      bytes: bytes.length,
    );
  }
}

class EntryIconWidget extends StatelessWidget {
  final String? iconDataUri;
  final double size;
  final String defaultIcon;

  const EntryIconWidget({super.key, this.iconDataUri, this.size = 44, this.defaultIcon = 'vpn_key'});

  @override
  Widget build(BuildContext context) {
    if (iconDataUri != null && iconDataUri!.startsWith('data:image/')) {
      final mime = iconDataUri!.split(';')[0].split(':')[1];
      if (mime == 'image/svg+xml') {
        return Container(
          width: size, height: size,
          decoration: BoxDecoration(
            color: const Color(0xFFB38B4D).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.image_outlined, color: Color(0xFFB38B4D)),
        );
      }
      try {
        final base64Str = iconDataUri!.split(',')[1];
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            base64Decode(base64Str),
            width: size, height: size,
            fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _fallback(),
          ),
        );
      } catch (_) {
        return _fallback();
      }
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFB38B4D).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(_iconFromName(defaultIcon), color: const Color(0xFFB38B4D)),
    );
  }

  static IconData _iconFromName(String name) => switch (name) {
    'vpn_key' => Icons.vpn_key_outlined,
    'credit_card' => Icons.credit_card_outlined,
    'badge' => Icons.badge_outlined,
    'terminal' => Icons.terminal_outlined,
    'note' => Icons.note_outlined,
    'folder' => Icons.folder_outlined,
    'globe' => Icons.language_outlined,
    'lock' => Icons.lock_outlined,
    'key' => Icons.key_outlined,
    'shield' => Icons.shield_outlined,
    'star' => Icons.star_outlined,
    'clock' => Icons.schedule_outlined,
    'history' => Icons.history_outlined,
    'search' => Icons.search_outlined,
    'filter' => Icons.filter_list_outlined,
    'upload' => Icons.upload_outlined,
    'download' => Icons.download_outlined,
    'file' => Icons.description_outlined,
    'users' => Icons.people_outlined,
    'fingerprint' => Icons.fingerprint,
    'paperclip' => Icons.attachment_outlined,
    'image' => Icons.image_outlined,
    'plane' => Icons.flight_takeoff,
    'warning' => Icons.warning_amber_outlined,
    'bolt' => Icons.bolt_outlined,
    'dice' => Icons.casino_outlined,
    'shuffle' => Icons.shuffle_outlined,
    'database' => Icons.storage_outlined,
    'gear' => Icons.settings_outlined,
    'sun' => Icons.light_mode_outlined,
    'moon' => Icons.dark_mode_outlined,
    _ => Icons.vpn_key_outlined,
  };
}
