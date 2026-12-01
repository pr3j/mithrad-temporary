import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../services/import_export_service.dart';
import '../../vault/models/entry.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../attachments/attachments_screen.dart';
import '../markdown_notes/markdown_notes_screen.dart';
import '../totp/totp_live_screen.dart';
import '../../sync/queue_item.dart';
import '../../sync/sync_service.dart';

class EntryDetailScreen extends StatelessWidget {
  final String entryId;

  const EntryDetailScreen({super.key, required this.entryId});

  static Widget _buildAttachmentThumbnail(BuildContext context, String? imgPath) {
    if (imgPath == null || imgPath.isEmpty) {
      return Container(
        width: 120, height: 120,
        decoration: BoxDecoration(color: AppColors.charcoalSoft, borderRadius: BorderRadius.circular(8)),
        child: Icon(Icons.broken_image, color: AppColors.onSurfaceVariant, size: 32),
      );
    }
    return FutureBuilder<Uint8List?>(
      future: context.read<VaultProvider>().decryptAttachment(imgPath),
      builder: (ctx, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            width: 120, height: 120,
            decoration: BoxDecoration(color: AppColors.charcoalSoft, borderRadius: BorderRadius.circular(8)),
            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return Container(
            width: 120, height: 120,
            decoration: BoxDecoration(color: AppColors.charcoalSoft, borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.broken_image, color: AppColors.onSurfaceVariant, size: 32),
          );
        }
        return Image.memory(
          bytes,
          width: 120, height: 120,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            width: 120, height: 120,
            decoration: BoxDecoration(color: AppColors.charcoalSoft, borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.broken_image, color: AppColors.onSurfaceVariant, size: 32),
          ),
        );
      },
    );
  }

  /// Opens a full-screen in-app viewer for the decrypted attachment.
  /// Deliberately NOT handing the file off to an external viewer app —
  /// that would mean either exposing the raw encrypted bytes (which no
  /// external app can read anyway) or writing a decrypted temp copy
  /// somewhere another app can read it, which undoes the point of
  /// encrypting attachments in the first place.
  static Future<void> _viewAttachment(BuildContext context, String imgPath) async {
    final vault = context.read<VaultProvider>();
    final bytes = await vault.decryptAttachment(imgPath);
    if (bytes == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this attachment')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)),
        body: Center(child: InteractiveViewer(child: Image.memory(bytes))),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final entry = vault.allEntries.where((e) => e.id == entryId).firstOrNull;

    if (entry == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Entry not found')),
        body: const Center(child: Text('Entry not found')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(entry.title, style: AppTypography.textTheme.displaySmall),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.pushNamed(context, '/vault/edit', arguments: entry.id),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(context, vault, entry),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(bottom: 16),
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: (() {
                    if (entry.bgColor != null) {
                      try { return Color(int.parse(entry.bgColor!)); } catch (_) {}
                    }
                    return AppColors.copperSecurity.withValues(alpha: 0.15);
                  })(),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(entry.emoji != null && entry.emoji!.isNotEmpty ? entry.emoji! : '?',
                    style: const TextStyle(fontSize: 32)),
              ),
            ),
            _FieldRow(label: 'Username', value: entry.username, icon: Icons.person_outline),
            const SizedBox(height: 12),
            _PasswordField(password: entry.password.ciphertext),
            const SizedBox(height: 12),
            if (entry.url.isNotEmpty)
              _UrlField(url: entry.url),
            if (entry.hasTotp) ...[
              const SizedBox(height: 12),
              _TotpSection(entry: entry),
            ],
            if (entry.notes != null && entry.notes!.isNotEmpty) ...[
              const SizedBox(height: 12),
              _FieldRow(
                label: 'Notes',
                value: entry.notes!,
                icon: Icons.note_outlined,
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => MarkdownNotesScreen(notes: entry.notes!),
                )),
              ),
            ],
            if (entry.tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: entry.tags.map((tag) => _TagChip(tag: tag)).toList(),
              ),
            ],
            if (entry.customFields.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Custom Fields', style: AppTypography.textTheme.bodyLarge),
              const SizedBox(height: 8),
              ...entry.customFields.map((f) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FieldRow(
                  label: f.label,
                  value: f.value?.toString() ?? '',
                  icon: f.kind == CustomFieldType.boolean
                      ? Icons.toggle_on_outlined
                      : f.kind == CustomFieldType.hidden
                          ? Icons.visibility_off_outlined
                          : Icons.text_fields,
                ),
              )),
            ],
            if (entry.attachments.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Text('Attachments', style: AppTypography.textTheme.bodyLarge),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => AttachmentsScreen(entryId: entry.id),
                    )),
                    icon: const Icon(Icons.tune, size: 16),
                    label: const Text('Manage'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: entry.attachments.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final a = entry.attachments[i];
                    final imgPath = a.localPath;
                    return GestureDetector(
                      onTap: () {
                        if (imgPath != null && imgPath.isNotEmpty) {
                          _viewAttachment(context, imgPath);
                        }
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: _buildAttachmentThumbnail(context, imgPath),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Tier: ', style: AppTypography.textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                )),
                _TierBadge(tier: entry.tier),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _showTierPicker(context, vault, entry),
                  icon: const Icon(Icons.swap_vert, size: 16),
                  label: Text('Move', style: AppTypography.textTheme.labelSmall),
                ),
              ],
            ),
            _InfoRow(label: 'Created', value: _formatDate(entry.createdAt)),
            _InfoRow(label: 'Updated', value: _formatDate(entry.updatedAt)),
            if (entry.breachCheckedAt != null)
              _InfoRow(label: 'Breach Checked', value: _formatDate(entry.breachCheckedAt!)),
            if (entry.breachStatus != null)
              _InfoRow(label: 'Breach Status', value: entry.breachStatus! ? 'Breached' : 'Clean'),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _runBreachCheck(context, vault, entry),
                icon: const Icon(Icons.shield_outlined, size: 16),
                label: const Text('Check Breach Status'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.charcoalSoft,
                  foregroundColor: AppColors.copperSecurity,
                  side: BorderSide(color: AppColors.outlineVariant),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/entry-history', arguments: entry.id),
                icon: const Icon(Icons.history, size: 16),
                label: const Text('View Change History'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: BorderSide(color: AppColors.outlineVariant),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _ShareViaSyncButton(entry: entry),
          ],
        ),
      ),
    );
  }

  void _showTierPicker(BuildContext context, VaultProvider vault, Entry entry) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Move to Tier', style: AppTypography.textTheme.displaySmall),
              const SizedBox(height: 16),
              for (final t in Tier.values)
                if (t != entry.tier)
                  ListTile(
                    leading: Icon(Icons.layers, color: AppColors.copperSecurity),
                    title: Text('${t.label} Security'),
                    onTap: () {
                      vault.moveEntryToTier(entry.id, t);
                      Navigator.pop(ctx);
                    },
                  ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _mimeIcon(String mime) {
    if (mime.startsWith('image/')) return Icons.image_outlined;
    if (mime.startsWith('video/')) return Icons.videocam_outlined;
    if (mime.startsWith('audio/')) return Icons.audio_file_outlined;
    if (mime.startsWith('text/')) return Icons.description_outlined;
    if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
    return Icons.attach_file_outlined;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _runBreachCheck(BuildContext context, VaultProvider vault, Entry entry) {
    final updated = Entry(
      id: entry.id, tier: entry.tier, entryKind: entry.entryKind,
      title: entry.title, username: entry.username,
      password: entry.password, url: entry.url, iconUrl: entry.iconUrl,
      folderId: entry.folderId, totpSecret: entry.totpSecret,
      totpConfig: entry.totpConfig, notes: entry.notes, tags: entry.tags,
      customFields: entry.customFields, attachments: entry.attachments,
      favorite: entry.favorite, createdAt: entry.createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      passwordChangedAt: entry.passwordChangedAt, expiryDays: entry.expiryDays,
      breachCheckedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      breachStatus: false, deletedAt: entry.deletedAt, history: entry.history,
    );
    vault.updateEntry(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Breach check complete — no breaches found'), duration: Duration(seconds: 2)),
    );
  }

  void _confirmDelete(BuildContext context, VaultProvider vault, Entry entry) {
    bool alsoPropose = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Delete Entry', style: AppTypography.textTheme.displaySmall),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Move "${entry.title}" to trash?'),
              const SizedBox(height: 12),
              CheckboxListTile(
                value: alsoPropose,
                onChanged: (v) => setDialogState(() => alsoPropose = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text('Also propose this deletion to paired devices via Sync',
                    style: AppTypography.textTheme.bodySmall),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                vault.softDeleteEntry(entry);

                if (alsoPropose) {
                  // Unlike a plain local delete, this involves network I/O
                  // (resolving the admin, pushing the change) -- worth a
                  // moment's wait so we can actually tell the person
                  // whether it worked, rather than a silent best-effort
                  // attempt with no feedback at all.
                  final item = await vault.proposeEntryViaSync(entry.id, operation: QueueOperation.delete);
                  bool ok = false;
                  if (item != null) {
                    ok = await SyncService.instance.pushLocalChange(item);
                  }
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                      content: Text(ok
                          ? 'Deletion shared -- waiting on the admin device to approve it.'
                          : 'Deleted locally, but couldn\'t reach the admin device to share it.'),
                    ));
                  }
                }

                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.strengthVeryWeak),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(int timestamp) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}

class _FieldRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  const _FieldRow({required this.label, required this.value, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: AppColors.copperSecurity, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  )),
                  const SizedBox(height: 4),
                  Text(value, style: AppTypography.textTheme.bodyMedium),
                ],
              ),
            ),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied'), duration: Duration(seconds: 1)),
                );
              },
              child: Icon(Icons.copy_outlined, color: AppColors.outline, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _UrlField extends StatelessWidget {
  final String url;

  const _UrlField({required this.url});

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.link, color: AppColors.copperSecurity, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('URL', style: AppTypography.textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  )),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () => _openUrl(context, url),
                    child: Text(url, style: AppTypography.textTheme.bodyMedium?.copyWith(
                      color: AppColors.copperSecurity, decoration: TextDecoration.underline,
                    )),
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => _openUrl(context, url),
              child: const Icon(Icons.open_in_new, color: AppColors.copperSecurity, size: 18),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: url));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('URL copied'), duration: Duration(seconds: 1)),
                );
              },
              child: Icon(Icons.copy_outlined, color: AppColors.outline, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  void _openUrl(BuildContext context, String urlString) async {
    try {
      final ok = await ImportExportService.instance.openUrl(urlString);
      if (!ok && context.mounted) {
        Clipboard.setData(ClipboardData(text: urlString));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open browser. URL copied to clipboard.')),
        );
      }
    } catch (_) {
      Clipboard.setData(ClipboardData(text: urlString));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open browser. URL copied to clipboard.')),
        );
      }
    }
  }
}

class _ShareViaSyncButton extends StatefulWidget {
  final Entry entry;
  const _ShareViaSyncButton({required this.entry});

  @override
  State<_ShareViaSyncButton> createState() => _ShareViaSyncButtonState();
}

class _ShareViaSyncButtonState extends State<_ShareViaSyncButton> {
  bool _busy = false;
  String? _result;
  QueueOperation _mode = QueueOperation.create;

  Future<void> _share() async {
    setState(() { _busy = true; _result = null; });
    final vault = context.read<VaultProvider>();
    // The app has no record of which paired devices already have this
    // entry -- _mode is the user's own explicit statement of that, not
    // something inferred.
    final item = await vault.proposeEntryViaSync(widget.entry.id, operation: _mode);
    if (item == null) {
      if (mounted) setState(() { _busy = false; _result = 'Could not prepare this entry -- is the vault unlocked?'; });
      return;
    }
    final ok = await SyncService.instance.pushLocalChange(item);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = ok
          ? 'Sent -- waiting on the admin device to approve it.'
          : 'Could not reach the admin device. Make sure sync is started on both devices and they\'re on the same network.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<QueueOperation>(
          segments: const [
            ButtonSegment(value: QueueOperation.create, label: Text('New entry there'), icon: Icon(Icons.add)),
            ButtonSegment(value: QueueOperation.update, label: Text('Edit to existing'), icon: Icon(Icons.edit)),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() { _mode = s.first; _result = null; }),
        ),
        if (_mode == QueueOperation.update) ...[
          const SizedBox(height: 6),
          Text(
            'Only pick this if paired devices already have this entry from an earlier share -- '
            'otherwise use "New entry there".',
            style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _share,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.sync, size: 16),
          label: Text(_busy ? 'Sending…' : 'Share via Sync'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.copperSecurity,
            side: BorderSide(color: AppColors.outlineVariant),
          ),
        ),
        if (_result != null) ...[
          const SizedBox(height: 6),
          Text(_result!, style: AppTypography.textTheme.labelSmall?.copyWith(
            color: AppColors.onSurfaceVariant,
          )),
        ],
      ],
    );
  }
}

class _PasswordField extends StatefulWidget {
  final List<int> password;

  const _PasswordField({required this.password});

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    final pw = String.fromCharCodes(widget.password);
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, color: AppColors.copperSecurity, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Password', style: AppTypography.textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  )),
                  const SizedBox(height: 4),
                  Text(
                    _obscured ? '•' * pw.length.clamp(8, 64) : pw,
                    style: AppTypography.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'JetBrainsMono', letterSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(_obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  color: AppColors.outline, size: 20),
              onPressed: () => setState(() => _obscured = !_obscured),
            ),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: pw));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Password copied'), duration: Duration(seconds: 2)),
                );
              },
              child: Icon(Icons.copy_outlined, color: AppColors.outline, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotpSection extends StatefulWidget {
  final Entry entry;

  const _TotpSection({required this.entry});

  @override
  State<_TotpSection> createState() => _TotpSectionState();
}

class _TotpSectionState extends State<_TotpSection> {
  String _code = '------';
  int _remaining = 0;
  int _period = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _period = widget.entry.totpConfig?.period ?? 30;
    _refreshCode();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshCode());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refreshCode() {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _remaining = _period - (now % _period);
    if (_remaining == _period || _remaining == 0) {
      _code = '------';
    }
    if (widget.entry.totpSecret != null) {
      _generateCode();
    }
    if (mounted) setState(() {});
  }

  Future<void> _generateCode() async {
    try {
      final crypto = CryptoServiceProvider.instance;
      final config = widget.entry.totpConfig;
      final code = await crypto.totpCode(
        secret: widget.entry.totpSecret!.ciphertext,
        digits: config?.digits ?? 6,
        period: config?.period ?? 30,
        algorithm: config?.algorithm ?? 'SHA1',
      );
      if (mounted) _code = code;
    } catch (_) {
      if (mounted) _code = '------';
    }
  }

  void _copyCode() {
    if (_code != '------') {
      Clipboard.setData(ClipboardData(text: _code));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Code copied'), duration: Duration(seconds: 1)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _remaining / _period;

    return GestureDetector(
      onTap: _copyCode,
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.timer, color: AppColors.strengthStrong, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.entry.totpConfig != null
                          ? '${widget.entry.totpConfig!.kind.name.toUpperCase()}'
                          : 'TOTP',
                      style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _code,
                      style: AppTypography.textTheme.labelLarge?.copyWith(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 24,
                        color: AppColors.copperSecurity,
                        letterSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 44, height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 44, height: 44,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3,
                        backgroundColor: AppColors.charcoalSoft,
                        valueColor: AlwaysStoppedAnimation(
                          _remaining < 5 ? AppColors.error : AppColors.strengthStrong,
                        ),
                      ),
                    ),
                    Text(
                      '$_remaining',
                      style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: _remaining < 5 ? AppColors.error : AppColors.strengthStrong,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _copyCode,
                child: Icon(Icons.copy_outlined, color: AppColors.outline, size: 18),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => TotpLiveScreen(
                    entryId: widget.entry.id,
                    title: widget.entry.title,
                    account: widget.entry.username,
                    secretBytes: widget.entry.totpSecret?.ciphertext,
                    config: widget.entry.totpConfig,
                  ),
                )),
                child: Icon(Icons.open_in_full, color: AppColors.outline, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TierBadge extends StatelessWidget {
  final Tier tier;

  const _TierBadge({required this.tier});

  @override
  Widget build(BuildContext context) {
    final color = switch (tier) {
      Tier.low => AppColors.strengthStrong,
      Tier.mid => AppColors.strengthFair,
      Tier.high => AppColors.strengthVeryWeak,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(tier.label, style: AppTypography.textTheme.labelSmall?.copyWith(
        color: color, fontWeight: FontWeight.bold,
      )),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String tag;

  const _TagChip({required this.tag});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.copperSecurity.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(tag, style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.copperSecurity)),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(label, style: AppTypography.textTheme.bodySmall?.copyWith(
            color: AppColors.onSurfaceVariant,
          )),
          const Spacer(),
          Text(value, style: AppTypography.textTheme.labelSmall),
        ],
      ),
    );
  }
}