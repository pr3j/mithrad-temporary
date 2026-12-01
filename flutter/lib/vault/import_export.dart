import 'dart:convert';
import 'dart:io';
import 'models/entry.dart';
import 'models/vault.dart';
import '../services/storage_helper.dart';

class ParsedEntry {
  final String title;
  final String username;
  final String password;
  final String url;
  final String? notes;
  final List<String> tags;
  final bool favorite;
  final String? totpUri;

  const ParsedEntry({
    required this.title, required this.username, required this.password,
    this.url = '', this.notes, this.tags = const [],
    this.favorite = false, this.totpUri,
  });
}

String parseTotpSecret(String? uri) {
  if (uri == null || uri.isEmpty) return '';
  if (!uri.startsWith('otpauth://')) return uri;
  try {
    final parsed = Uri.parse(uri);
    final secret = parsed.queryParameters['secret'] ?? '';
    return secret;
  } catch (_) {
    return uri;
  }
}

/// Parses the digits/period/algorithm query params an `otpauth://` URI
/// can carry, defaulting to the standard 6/30/SHA1 for anything missing
/// or malformed. Kept separate from [parseTotpSecret] (which existed
/// first and other code may still call for just the secret) rather than
/// changing that function's signature.
///
/// FOUND while auditing this file, not something the import path was
/// ever seen to get right: the caller (import_export_screen.dart) was
/// hardcoding `TotpConfigData(kind: TotpKind.totp)` and silently
/// discarding whatever digits/period/algorithm the source service
/// actually used. An imported secret from a service using 8-digit codes
/// or SHA256 would generate codes that simply don't match what that
/// service expects -- a real, user-facing correctness bug, not a
/// hypothetical one; it would surface as "why doesn't my imported 2FA
/// code work" with nothing in the UI pointing at why.
Map<String, dynamic> parseTotpUriParams(String? uri) {
  final defaults = {'digits': 6, 'period': 30, 'algorithm': 'SHA1'};
  if (uri == null || uri.isEmpty || !uri.startsWith('otpauth://')) return defaults;
  try {
    final parsed = Uri.parse(uri);
    final qp = parsed.queryParameters;
    final digits = int.tryParse(qp['digits'] ?? '') ?? 6;
    final period = int.tryParse(qp['period'] ?? '') ?? 30;
    final algorithm = (qp['algorithm'] ?? 'SHA1').toUpperCase();
    return {
      'digits': (digits == 6 || digits == 8) ? digits : 6, // matches the app's own UI constraint (entry_form_screen only offers 6/8)
      'period': period > 0 ? period : 30,
      'algorithm': ['SHA1', 'SHA256', 'SHA512'].contains(algorithm) ? algorithm : 'SHA1',
    };
  } catch (_) {
    return defaults;
  }
}

// ── Bitwarden JSON ────────────────────────────────────────────────────────────

List<ParsedEntry> parseBitwardenJson(String raw) {
  final data = jsonDecode(raw) as Map<String, dynamic>;
  final items = data['items'] as List<dynamic>? ?? [];
  final results = <ParsedEntry>[];
  for (final item in items) {
    final map = item as Map<String, dynamic>;
    final type = map['type'] as int?;
    if (type != 1) continue; // Only Login items
    final login = map['login'] as Map<String, dynamic>?;
    final uris = login?['uris'] as List<dynamic>?;
    final url = (uris != null && uris.isNotEmpty)
        ? (uris.first as Map<String, dynamic>)['uri'] as String? ?? ''
        : '';
    results.add(ParsedEntry(
      title: map['name'] as String? ?? '',
      username: login?['username'] as String? ?? '',
      password: login?['password'] as String? ?? '',
      url: url,
      notes: map['notes'] as String?,
      totpUri: login?['totp'] as String?,
      favorite: map['favorite'] as bool? ?? false,
    ));
  }
  return results;
}

// ── LastPass CSV ──────────────────────────────────────────────────────────────

List<ParsedEntry> parseLastpassCsv(String raw) {
  final lines = raw.split(RegExp(r'\r?\n'));
  if (lines.isEmpty) return [];
  final headers = _parseCsvLine(lines.first);
  final nameIdx = headers.indexWhere((h) => h == 'name');
  final urlIdx = headers.indexWhere((h) => h == 'url');
  final usernameIdx = headers.indexWhere((h) => h == 'username');
  final passwordIdx = headers.indexWhere((h) => h == 'password');
  final totpIdx = headers.indexWhere((h) => h == 'totp');
  final extraIdx = headers.indexWhere((h) => h == 'extra');
  final groupingIdx = headers.indexWhere((h) => h == 'grouping');
  final favIdx = headers.indexWhere((h) => h == 'fav');

  final results = <ParsedEntry>[];
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final cols = _parseCsvLine(line);
    final url = urlIdx >= 0 && urlIdx < cols.length ? cols[urlIdx] : '';
    if (url == 'http://sn') continue; // Skip secure notes
    results.add(ParsedEntry(
      title: nameIdx >= 0 && nameIdx < cols.length ? cols[nameIdx] : '',
      username: usernameIdx >= 0 && usernameIdx < cols.length ? cols[usernameIdx] : '',
      password: passwordIdx >= 0 && passwordIdx < cols.length ? cols[passwordIdx] : '',
      url: url,
      notes: extraIdx >= 0 && extraIdx < cols.length ? cols[extraIdx] : null,
      tags: groupingIdx >= 0 && groupingIdx < cols.length && cols[groupingIdx].isNotEmpty
          ? [cols[groupingIdx]]
          : [],
      favorite: favIdx >= 0 && favIdx < cols.length ? cols[favIdx] == '1' : false,
      totpUri: totpIdx >= 0 && totpIdx < cols.length ? cols[totpIdx] : null,
    ));
  }
  return results;
}

// ── 1Password CSV ─────────────────────────────────────────────────────────────

List<ParsedEntry> parse1PasswordCsv(String raw) {
  final lines = raw.split(RegExp(r'\r?\n'));
  if (lines.isEmpty) return [];
  final headers = _parseCsvLine(lines.first).map((h) => h.toLowerCase()).toList();

  final titleIdx = _bestMatch(headers, ['title', 'name']);
  final usernameIdx = _bestMatch(headers, ['username', 'email', 'login name']);
  final passwordIdx = _bestMatch(headers, ['password']);
  final urlIdx = _bestMatch(headers, ['url', 'website']);
  final notesIdx = _bestMatch(headers, ['notes', 'note']);
  final typeIdx = _bestMatch(headers, ['type', 'category']);

  final results = <ParsedEntry>[];
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final cols = _parseCsvLine(line);
    if (typeIdx >= 0 && typeIdx < cols.length) {
      final t = cols[typeIdx].toLowerCase();
      if (t != 'login' && t != 'web form' && t.isNotEmpty) continue;
    }
    results.add(ParsedEntry(
      title: titleIdx >= 0 && titleIdx < cols.length ? cols[titleIdx] : '',
      username: usernameIdx >= 0 && usernameIdx < cols.length ? cols[usernameIdx] : '',
      password: passwordIdx >= 0 && passwordIdx < cols.length ? cols[passwordIdx] : '',
      url: urlIdx >= 0 && urlIdx < cols.length ? cols[urlIdx] : '',
      notes: notesIdx >= 0 && notesIdx < cols.length ? cols[notesIdx] : null,
    ));
  }
  return results;
}

// ── Mithrad JSON ──────────────────────────────────────────────────────────────

List<ParsedEntry> parseMithradJson(String raw) {
  final data = jsonDecode(raw);
  final items = (data is List) ? data : (data as Map)['entries'] ?? [];
  return (items as List).map((e) {
    final m = e as Map<String, dynamic>;
    return ParsedEntry(
      title: m['title'] as String? ?? '',
      username: m['username'] as String? ?? '',
      password: m['password'] as String? ?? '',
      url: m['url'] as String? ?? '',
      notes: m['notes'] as String?,
      tags: (m['tags'] as List<dynamic>?)?.cast<String>() ?? [],
      favorite: m['favorite'] as bool? ?? false,
      totpUri: m['totp_uri'] as String?,
    );
  }).toList();
}

// ── Export serializers ────────────────────────────────────────────────────────

String buildJsonExport(List<Entry> entries) {
  final data = entries.map((e) => {
    'title': e.title,
    'username': e.username,
    'password': String.fromCharCodes(e.password.ciphertext),
    'url': e.url,
    'notes': e.notes,
    'tags': e.tags,
    'favorite': e.favorite,
    'kind': e.entryKind.name,
    'emoji': e.emoji,
    'bg_color': e.bgColor,
    'tier': e.tier.value,
    'totp_uri': e.totpSecret != null
        ? String.fromCharCodes(e.totpSecret!.ciphertext)
        : null,
    'custom_fields': e.customFields.map((f) => f.toJson()).toList(),
  }).toList();
  return const JsonEncoder.withIndent('  ').convert(data);
}

String buildCsvExport(List<Entry> entries) {
  final buf = StringBuffer('name,url,username,password,notes\n');
  for (final e in entries) {
    buf.write('${_csvEscape(e.title)},');
    buf.write('${_csvEscape(e.url)},');
    buf.write('${_csvEscape(e.username)},');
    buf.write('${_csvEscape(String.fromCharCodes(e.password.ciphertext))},');
    buf.writeln(_csvEscape(e.notes ?? ''));
  }
  return buf.toString();
}

// ── File I/O ──────────────────────────────────────────────────────────────────

Future<String> exportToFile(String content, String filename) async {
  final dirPath = await getPublicStorageDir();
  final dir = Directory(dirPath);
  if (!await dir.exists()) await dir.create(recursive: true);
  final file = File('$dirPath/$filename');
  await file.writeAsString(content);
  return file.path;
}

// ── Helpers ────────────────────────────────────────────────────────────────────

List<String> _parseCsvLine(String line) {
  final result = <String>[];
  var current = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      inQuotes = !inQuotes;
    } else if (c == ',' && !inQuotes) {
      result.add(current.toString().trim());
      current = StringBuffer();
    } else {
      current.write(c);
    }
  }
  result.add(current.toString().trim());
  return result;
}

String _csvEscape(String s) {
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

int _bestMatch(List<String> headers, List<String> candidates) {
  for (final c in candidates) {
    final idx = headers.indexWhere((h) => h == c);
    if (idx >= 0) return idx;
  }
  return -1;
}
