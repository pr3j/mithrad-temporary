import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../services/import_export_service.dart';
import '../../vault/models/entry.dart';
import '../../vault/models/encrypted_blob.dart';
import '../../vault/providers/vault_provider.dart';
import '../../vault/import_export.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../providers/auth/auth_provider.dart';
import '../../shared/widgets/mithrad_card.dart';

class ImportExportScreen extends StatelessWidget {
  const ImportExportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Import / Export', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Import', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            _FormatTile(
              icon: Icons.abc,
              label: 'Bitwarden',
              description: '.json (unencrypted export)',
              onTap: () => _showImportDialog(context, 'bitwarden_json'),
            ),
            _FormatTile(
              icon: Icons.lock_outline,
              label: 'LastPass',
              description: '.csv',
              onTap: () => _showImportDialog(context, 'lastpass_csv'),
            ),
            _FormatTile(
              icon: Icons.vpn_key_outlined,
              label: '1Password',
              description: '.csv (desktop export)',
              onTap: () => _showImportDialog(context, '1password_csv'),
            ),
            _FormatTile(
              icon: Icons.description_outlined,
              label: 'Mithrad',
              description: '.json or .csv',
              onTap: () => _showImportDialog(context, 'mithrad_json'),
            ),
            const SizedBox(height: 24),
            Text('Export', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _export(context, 'json'),
                icon: const Icon(Icons.download_outlined),
                label: Text('Export as JSON'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _export(context, 'csv'),
                icon: const Icon(Icons.download),
                label: Text('Export as CSV'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: const BorderSide(color: AppColors.copperSecurity),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showImportDialog(BuildContext context, String format) async {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Opening file picker...'), duration: Duration(seconds: 1)),
    );
    try {
      context.read<AuthProvider>().setIgnoreNextPause(true);
      final text = await ImportExportService.instance.pickFile();
      if (text != null && context.mounted) {
        _doImport(context, format, text);
      }
    } catch (e) {
      if (context.mounted) {
        _showSnack(context, 'File picker failed: $e');
      }
    }
  }

  void _doImport(BuildContext context, String format, String raw) {
    if (raw.trim().isEmpty) {
      _showSnack(context, 'No data provided');
      return;
    }
    try {
      List<ParsedEntry> parsed;
      switch (format) {
        case 'bitwarden_json':
          parsed = parseBitwardenJson(raw);
          break;
        case 'lastpass_csv':
          parsed = parseLastpassCsv(raw);
          break;
        case '1password_csv':
          parsed = parse1PasswordCsv(raw);
          break;
        case 'mithrad_json':
          parsed = parseMithradJson(raw);
          break;
        default:
          _showSnack(context, 'Unknown format');
          return;
      }
      if (parsed.isEmpty) {
        _showSnack(context, 'No entries found in the data');
        return;
      }
      final vault = context.read<VaultProvider>();
      final crypto = CryptoServiceProvider.instance;
      var count = 0;
      for (final p in parsed) {
        final entry = Entry(
          id: crypto.generateUuid(),
          tier: vault.selectedTier,
          entryKind: EntryKind.login,
          title: p.title,
          username: p.username,
          password: EncryptedBlob(
            nonce: List.filled(12, 0),
            ciphertext: p.password.codeUnits,
          ),
          url: p.url,
          notes: p.notes,
          tags: p.tags,
          favorite: p.favorite,
          totpSecret: p.totpUri != null && p.totpUri!.isNotEmpty
              ? EncryptedBlob(nonce: List.filled(12, 0), ciphertext: parseTotpSecret(p.totpUri!).codeUnits)
              : null,
          totpConfig: p.totpUri != null && p.totpUri!.isNotEmpty
              ? () {
                  final params = parseTotpUriParams(p.totpUri);
                  return TotpConfigData(
                    kind: TotpKind.totp,
                    digits: params['digits'] as int,
                    period: params['period'] as int,
                    algorithm: params['algorithm'] as String,
                  );
                }()
              : null,
          createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        );
        vault.addEntry(entry);
        count++;
      }
      _showSnack(context, 'Imported $count entries');
    } catch (e) {
      _showSnack(context, 'Import failed: $e');
    }
  }

  Future<void> _export(BuildContext context, String format) async {
    final vault = context.read<VaultProvider>();
    final entries = vault.allEntries;
    if (entries.isEmpty) {
      _showSnack(context, 'No entries to export');
      return;
    }
    final ext = format == 'json' ? '.json' : '.csv';
    final nameCtrl = TextEditingController(text: 'mithrad_export');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Export as $format', style: AppTypography.textTheme.displaySmall),
        content: TextField(
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: 'File name',
            suffixText: ext,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Export')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) {
      nameCtrl.dispose();
      return;
    }
    try {
      final content = format == 'json' ? buildJsonExport(entries) : buildCsvExport(entries);
      final filename = '${nameCtrl.text.trim()}$ext';
      nameCtrl.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose save location...'), duration: Duration(seconds: 1)),
      );
      context.read<AuthProvider>().setIgnoreNextPause(true);
      final uri = await ImportExportService.instance.exportFile(filename, content);
      if (uri != null && context.mounted) {
        _showSnack(context, 'Exported successfully');
      }
    } catch (e) {
      _showSnack(context, 'Export failed: $e');
    }
  }

  void _showSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  String _formatLabel(String format) => switch (format) {
    'bitwarden_json' => 'Bitwarden',
    'lastpass_csv' => 'LastPass',
    '1password_csv' => '1Password',
    'mithrad_json' => 'Mithrad',
    _ => format,
  };
}

class _FormatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  const _FormatTile({required this.icon, required this.label, required this.description, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: AppColors.copperSecurity),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.textTheme.bodyMedium),
                    Text(description, style: AppTypography.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.outline),
            ],
          ),
        ),
      ),
    );
  }
}
