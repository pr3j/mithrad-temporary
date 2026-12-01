import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../services/hibp_lookup.dart';
import '../../services/import_export_service.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/providers/vault_provider.dart';

class BreachCheckScreen extends StatefulWidget {
  const BreachCheckScreen({super.key});

  @override
  State<BreachCheckScreen> createState() => _BreachCheckScreenState();
}

class _BreachCheckScreenState extends State<BreachCheckScreen> {
  bool _scanning = false;
  String? _dbPath;
  int _dbFileSizeBytes = 0;
  bool _dbReady = false;
  int _breachedCount = 0;
  int _cleanCount = 0;
  int _errorCount = 0;
  String _statusMessage = '';

  static String _formatBytes(int bytes) {
    if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
    if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
    if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final entries = vault.allEntries;
    final unchecked = entries.where((e) => e.breachCheckedAt == null).length;

    return Scaffold(
      appBar: AppBar(title: Text('Breach Check', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text(
              'Automatically checks all passwords in the current vault against a local HIBP SHA-1 hash database. '
              'The database file stays on disk and is searched directly -- it is never loaded into memory, so the '
              'full multi-gigabyte HIBP export works correctly.',
              style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),

            // Database section
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Breach Database', style: AppTypography.textTheme.bodyLarge?.copyWith(
                      color: AppColors.copperSecurity,
                    )),
                    const SizedBox(height: 8),
                    Text(
                      'Download the HIBP (Have I Been Pwned) SHA-1 password hash database '
                      'from haveibeenpwned.com/Passwords. Choose the "Ordered by hash" '
                      'text file, then import it below.',
                      style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => ImportExportService.instance.openUrl('https://haveibeenpwned.com/Passwords'),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Open download page'),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _dbPath == null ? _pickDatabase : _clearDatabase,
                        icon: Icon(_dbPath == null ? Icons.folder_open : Icons.close),
                        label: Text(_dbPath == null ? 'Choose Database File' : 'Remove Database'),
                      ),
                    ),
                    if (_dbReady) ...[
                      const SizedBox(height: 8),
                      Text('Database ready (${_formatBytes(_dbFileSizeBytes)})', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                      )),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Scan section
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vault Scan', style: AppTypography.textTheme.bodyLarge?.copyWith(
                      color: AppColors.copperSecurity,
                    )),
                    const SizedBox(height: 8),
                    Text('${entries.length} total entries, $unchecked unchecked',
                        style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: (_scanning || !_dbReady || entries.isEmpty) ? null : () => _scanAll(vault),
                        icon: _scanning
                            ? SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onSurface))
                            : const Icon(Icons.shield_outlined),
                        label: Text(_scanning ? 'Scanning...' : 'Scan All Entries'),
                      ),
                    ),
                    if (_statusMessage.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(_statusMessage, style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                    ],
                  ],
                ),
              ),
            ),

            // Results
            if (_breachedCount > 0 || _cleanCount > 0 || _errorCount > 0) ...[
              const SizedBox(height: 24),
              Text('Results', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              MithradCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _resultBadge(Icons.warning_amber, AppColors.error, 'Breached', _breachedCount),
                      const SizedBox(width: 16),
                      _resultBadge(Icons.check_circle_outline, AppColors.primary, 'Clean', _cleanCount),
                      const SizedBox(width: 16),
                      _resultBadge(Icons.error_outline, AppColors.onSurfaceVariant, 'Errors', _errorCount),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resultBadge(IconData icon, Color color, String label, int count) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 4),
          Text('$count', style: AppTypography.textTheme.bodyLarge?.copyWith(
            color: color, fontWeight: FontWeight.bold,
          )),
          Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
        ],
      ),
    );
  }

  Future<void> _pickDatabase() async {
    try {
      final path = await ImportExportService.instance.pickFile();
      if (path == null || path.isEmpty) return;
      if (!mounted) return;
      setState(() => _dbPath = path);
      await _loadDatabaseFile(path);
    } catch (_) {}
  }

  /// Copies the picked file into app storage and validates its format --
  /// deliberately does NOT read the file's contents into memory beyond a
  /// small validation sample. The real HIBP "ordered by hash" export is
  /// ~850 million lines / 30+ GB; it is searched on disk via [HibpLookup]
  /// at scan time instead (see that file for why and how).
  Future<void> _loadDatabaseFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;

      final dir = await getApplicationDocumentsDirectory();
      final dbDir = Directory('${dir.path}/breach_db');
      if (!await dbDir.exists()) await dbDir.create(recursive: true);
      final destFile = File('${dbDir.path}/hibp_hashes.txt');
      if (!await destFile.exists()) {
        await file.copy(destFile.path);
      }

      final size = await destFile.length();
      if (size == 0) {
        setState(() => _statusMessage = 'That file is empty.');
        return;
      }

      // Validate the format (HASH:COUNT) against just the first line,
      // without reading the rest of a potentially multi-gigabyte file.
      final raf = await destFile.open(mode: FileMode.read);
      final sample = await raf.read(64);
      await raf.close();
      final firstLine = String.fromCharCodes(sample).split('\n').first.replaceAll('\r', '');
      final looksValid = RegExp(r'^[0-9A-Fa-f]{40}:\d+').hasMatch(firstLine);
      if (!looksValid) {
        setState(() => _statusMessage =
            'That file doesn\'t look like an "ordered by hash" HIBP export (expected lines like HASH:COUNT).');
        return;
      }

      setState(() {
        _dbPath = destFile.path;
        _dbFileSizeBytes = size;
        _dbReady = true;
        _statusMessage = 'Database ready.';
      });
    } catch (_) {
      setState(() => _statusMessage = 'Failed to load database file');
    }
  }

  void _clearDatabase() {
    setState(() {
      _dbPath = null;
      _dbFileSizeBytes = 0;
      _dbReady = false;
      _statusMessage = '';
    });
  }

  Future<void> _scanAll(VaultProvider vault) async {
    setState(() {
      _scanning = true;
      _breachedCount = 0;
      _cleanCount = 0;
      _errorCount = 0;
      _statusMessage = 'Scanning...';
    });

    final entries = vault.allEntries;
    var breached = 0, clean = 0, errors = 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    HibpLookup? lookup;
    try {
      lookup = await HibpLookup.open(File(_dbPath!));

      for (var i = 0; i < entries.length; i++) {
        if (!mounted) break;
        final entry = entries[i];

        setState(() {
          _statusMessage = '${i + 1}/${entries.length}: ${entry.title}';
        });

        try {
          final pwStr = String.fromCharCodes(entry.password.ciphertext);
          final sha1 = crypto.sha1.convert(utf8.encode(pwStr)).toString().toUpperCase();
          final found = (await lookup.lookup(sha1)) != null;

          final updated = entry.copyWith(
            breachCheckedAt: now,
            breachStatus: found,
          );
          vault.updateEntry(updated);

          if (found) {
            breached++;
          } else {
            clean++;
          }

          // Small delay so UI stays responsive / progress is readable.
          await Future.delayed(const Duration(milliseconds: 50));
        } catch (_) {
          errors++;
        }
      }
    } finally {
      await lookup?.close();
    }

    if (mounted) {
      setState(() {
        _scanning = false;
        _breachedCount = breached;
        _cleanCount = clean;
        _errorCount = errors;
        _statusMessage = breached > 0
            ? '$breached breached password${breached > 1 ? 's' : ''} found!'
            : 'All $clean entries clean.';
      });
    }
  }
}