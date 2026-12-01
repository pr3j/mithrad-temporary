import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../services/import_export_service.dart';
import '../../vault/models/entry.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';
import '../../vault/models/encrypted_blob.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../providers/auth/auth_provider.dart';

const _uuid = Uuid();

class KindFieldMeta {
  final bool showUsername;
  final String usernameLabel;
  final bool showPassword;
  final String passwordLabel;
  final bool showUrl;
  final bool showNotes;
  final List<({String label, CustomFieldType kind})> customFieldTemplates;

  const KindFieldMeta({
    required this.showUsername,
    this.usernameLabel = 'Username / Email',
    required this.showPassword,
    this.passwordLabel = 'Password',
    required this.showUrl,
    this.showNotes = true,
    this.customFieldTemplates = const [],
  });
}

final _kindMeta = {
  EntryKind.login: KindFieldMeta(
    showUsername: true, usernameLabel: 'Username / Email',
    showPassword: true, passwordLabel: 'Password',
    showUrl: true,
  ),
  EntryKind.creditCard: KindFieldMeta(
    showUsername: true, usernameLabel: 'Cardholder Name',
    showPassword: true, passwordLabel: 'CVV',
    showUrl: false,
    customFieldTemplates: [
      (label: 'Card Number', kind: CustomFieldType.hidden),
      (label: 'Expiry Date', kind: CustomFieldType.text),
      (label: 'Billing Address', kind: CustomFieldType.text),
      (label: 'Bank / Issuer', kind: CustomFieldType.text),
      (label: 'PIN', kind: CustomFieldType.hidden),
    ],
  ),
  EntryKind.identity: KindFieldMeta(
    showUsername: true, usernameLabel: 'Full Name',
    showPassword: false,
    showUrl: false,
    customFieldTemplates: [
      (label: 'Date of Birth', kind: CustomFieldType.text),
      (label: 'Email', kind: CustomFieldType.text),
      (label: 'Phone', kind: CustomFieldType.text),
      (label: 'Address', kind: CustomFieldType.text),
      (label: 'Passport Number', kind: CustomFieldType.hidden),
      (label: 'National ID', kind: CustomFieldType.hidden),
      (label: 'Driver License', kind: CustomFieldType.hidden),
    ],
  ),
  EntryKind.sshKey: KindFieldMeta(
    showUsername: true, usernameLabel: 'Host / Server',
    showPassword: true, passwordLabel: 'Passphrase (if any)',
    showUrl: false,
    customFieldTemplates: [
      (label: 'Public Key', kind: CustomFieldType.text),
      (label: 'Private Key', kind: CustomFieldType.hidden),
      (label: 'Key Type', kind: CustomFieldType.text),
      (label: 'Fingerprint', kind: CustomFieldType.text),
    ],
  ),
  EntryKind.secureNote: KindFieldMeta(
    showUsername: false,
    showPassword: false,
    showUrl: false,
  ),
  EntryKind.folder: KindFieldMeta(
    showUsername: false,
    showPassword: false,
    showUrl: false,
  ),
};

class EntryFormScreen extends StatefulWidget {
  final String? editId;
  final EntryKind? initialKind;

  const EntryFormScreen({super.key, this.editId, this.initialKind});

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleCtrl;
  late TextEditingController _usernameCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _urlCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _totpSecretCtrl;
  Tier _tier = Tier.mid;
  EntryKind _kind = EntryKind.login;
  bool _favorite = false;
  bool _generatePassword = false;
  bool _hasTotp = false;
  TotpKind _totpKind = TotpKind.totp;
  int _totpDigits = 6;
  int _totpPeriod = 30;
  String _totpAlgorithm = 'SHA1';
  List<String> _tags = [];
  late TextEditingController _tagCtrl;
  List<({String id, String label, CustomFieldType kind, String value})> _customFields = [];
  List<({String id, String filename, String localPath, int size})> _attachments = [];
  String? _emoji;
  String? _bgColor;

  static const _bgColors = [
    null,
    '0xFFD55C6B',
    '0xFFFF7A90',
    '0xFFFFB454',
    '0xFFF4D35E',
    '0xFF7BE495',
    '0xFF73E2A7',
    '0xFF5DD6B3',
    '0xFF8BE9FD',
    '0xFF2E8BCF',
    '0xFFBD93F9',
    '0xFFD6A24D',
    '0xFF66708A',
    '0xFF272B37',
  ];

  Color? _colorFromHex(String? hex) {
    if (hex == null) return null;
    try {
      return Color(int.parse(hex));
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController();
    _usernameCtrl = TextEditingController();
    _passwordCtrl = TextEditingController();
    _urlCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    _totpSecretCtrl = TextEditingController();
    _tagCtrl = TextEditingController();

    if (widget.editId != null) {
      final vault = context.read<VaultProvider>();
      final entry = vault.allEntries.where((e) => e.id == widget.editId).firstOrNull;
      if (entry != null) {
        _titleCtrl.text = entry.title;
        _usernameCtrl.text = entry.username;
        _passwordCtrl.text = String.fromCharCodes(entry.password.ciphertext);
        _urlCtrl.text = entry.url;
        _notesCtrl.text = entry.notes ?? '';
        _tier = entry.tier;
        _kind = entry.entryKind;
        _favorite = entry.favorite;
        _hasTotp = entry.hasTotp;
        if (entry.totpConfig != null) {
          _totpKind = entry.totpConfig!.kind;
          _totpDigits = entry.totpConfig!.digits;
          _totpPeriod = entry.totpConfig!.period;
          _totpAlgorithm = entry.totpConfig!.algorithm;
        }
        if (entry.totpSecret != null) {
          _totpSecretCtrl.text = String.fromCharCodes(entry.totpSecret!.ciphertext);
        }
        _emoji = entry.emoji;
        _bgColor = entry.bgColor;
        _tags = List.from(entry.tags);
        _customFields = entry.customFields.map((f) => (
          id: f.id,
          label: f.label,
          kind: f.kind,
          value: f.value?.toString() ?? '',
        )).toList();
        _attachments = entry.attachments.map((a) => (
          id: a.id,
          filename: a.filename,
          localPath: a.localPath ?? '',
          size: a.size,
        )).toList();
      }
    } else if (widget.initialKind != null) {
      _kind = widget.initialKind!;
      _applyKindTemplates();
    }
  }

  void _applyKindTemplates() {
    final meta = _kindMeta[_kind]!;
    _customFields = meta.customFieldTemplates.map((t) => (
      id: _uuid.v4(),
      label: t.label,
      kind: t.kind,
      value: '',
    )).toList();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _urlCtrl.dispose();
    _notesCtrl.dispose();
    _totpSecretCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  static const _emojiPickerItems = [
    '🔑', '🖥️', '📧', '🏦', '💳', '🆔', '🎮', '📱',
    '🌐', '☁️', '🛒', '👤', '📘', '📸', '🎵', '💬',
    '💼', '📁', '📊', '🏢', '📋', '✉️', '🏠', '🔒',
    '🎓', '🏥', '✈️', '🛡️', '🎁', '⭐', '🔐', '📝',
  ];

  Widget _buildEmojiPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Icon', style: AppTypography.textTheme.bodySmall),
            const Spacer(),
            if (_emoji != null)
              GestureDetector(
                onTap: () => setState(() => _emoji = null),
                child: Text('Clear', style: AppTypography.textTheme.labelSmall?.copyWith(
                  color: AppColors.error,
                )),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _emojiPickerItems.map((e) => GestureDetector(
            onTap: () => setState(() => _emoji = e),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _emoji == e
                    ? AppColors.copperSecurity.withValues(alpha: 0.25)
                    : AppColors.charcoalSoft.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(8),
                border: _emoji == e
                    ? Border.all(color: AppColors.copperSecurity, width: 2)
                    : null,
              ),
              alignment: Alignment.center,
              child: Text(e, style: const TextStyle(fontSize: 18)),
            ),
          )).toList(),
        ),
      ],
    );
  }

  void _onKindChanged(EntryKind kind) {
    setState(() {
      _kind = kind;
      if (widget.editId == null) {
        _applyKindTemplates();
      }
    });
  }

  void _addCustomField() {
    final labelCtrl = TextEditingController();
    String kindVal = 'text';
    String? valueVal;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('New Custom Field', style: AppTypography.textTheme.displaySmall),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Field label'),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: kindVal,
                decoration: const InputDecoration(labelText: 'Type'),
                dropdownColor: AppColors.surfaceContainer,
                items: ['text', 'hidden', 'boolean'].map((k) => DropdownMenuItem(
                  value: k,
                  child: Text(k[0].toUpperCase() + k.substring(1)),
                )).toList(),
                onChanged: (v) => setDlgState(() => kindVal = v!),
              ),
              if (kindVal != 'boolean') ...[
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(labelText: 'Default value (optional)'),
                  onChanged: (v) => valueVal = v,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (labelCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                setState(() {
                  _customFields.add((
                    id: _uuid.v4(),
                    label: labelCtrl.text.trim(),
                    kind: CustomFieldType.values.firstWhere((t) => t.name == kindVal),
                    value: valueVal ?? '',
                  ));
                });
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    labelCtrl.dispose();
  }

  Future<void> _pickAttachment() async {
    try {
      context.read<AuthProvider>().setIgnoreNextPause(true);
      final path = await ImportExportService.instance.pickImage();
      if (path == null || path.isEmpty) return;
      if (!mounted) return;

      final srcFile = File(path);
      if (!await srcFile.exists()) return;

      final entryId = widget.editId ?? DateTime.now().microsecondsSinceEpoch.toString();
      final vault = context.read<VaultProvider>();
      final result = await vault.importAttachment(sourcePath: path, entryId: entryId);
      if (result == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Attachments need the vault unlocked with the real password')),
          );
        }
        return;
      }

      final name = srcFile.uri.pathSegments.last;

      if (mounted) {
        setState(() {
          _attachments.add((
            id: _uuid.v4(),
            filename: name,
            localPath: result.path,
            size: result.size,
          ));
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add attachment: $e')),
        );
      }
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final vault = context.read<VaultProvider>();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final id = widget.editId ?? DateTime.now().microsecondsSinceEpoch.toString();

    final totpConfig = _hasTotp ? TotpConfigData(
      kind: _totpKind,
      digits: _totpDigits,
      period: _totpPeriod,
      algorithm: _totpAlgorithm,
    ) : null;

    final entryCustomFields = _customFields.map((f) => CustomField(
      id: f.id,
      label: f.label,
      kind: f.kind,
      value: f.value,
    )).toList();

    final entryAttachments = _attachments.map((a) => Attachment(
      id: a.id,
      filename: a.filename,
      mimeType: 'image/webp',
      size: a.size,
      localPath: a.localPath,
    )).toList();

    if (widget.editId != null) {
      final existing = vault.allEntries.where((e) => e.id == widget.editId).firstOrNull;
      if (existing != null) {
        final crypto = CryptoServiceProvider.instance;
        final history = <HistoryRecord>[];
        void record(String field, String oldVal, String newVal) {
          if (oldVal != newVal) {
            history.add(HistoryRecord(
              id: crypto.generateUuid(),
              timestamp: now,
              field: field,
              oldValue: HistoryValue.plain,
              newValue: HistoryValue.plain,
            ));
          }
        }
        record('title', existing.title, _titleCtrl.text);
        record('username', existing.username, _usernameCtrl.text);
        if (_passwordCtrl.text.isNotEmpty && String.fromCharCodes(existing.password.ciphertext) != _passwordCtrl.text) {
          history.add(HistoryRecord(
            id: crypto.generateUuid(), timestamp: now, field: 'password',
            oldValue: HistoryValue.redacted, newValue: HistoryValue.redacted,
          ));
        }
        record('url', existing.url, _urlCtrl.text);
        record('notes', existing.notes ?? '', _notesCtrl.text);
        if (existing.totpSecret != null || _hasTotp) {
          final oldSecret = existing.totpSecret != null ? String.fromCharCodes(existing.totpSecret!.ciphertext) : '';
          final newSecret = _hasTotp ? _totpSecretCtrl.text : '';
          if (oldSecret != newSecret) {
            history.add(HistoryRecord(
              id: crypto.generateUuid(), timestamp: now, field: 'totp_secret',
              oldValue: HistoryValue.redacted, newValue: HistoryValue.redacted,
            ));
          }
        }
        final updated = Entry(
          id: existing.id,
          tier: _tier,
          entryKind: _kind,
          title: _titleCtrl.text,
          emoji: _emoji,
          bgColor: _bgColor,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text.isNotEmpty
              ? EncryptedBlob(nonce: existing.password.nonce, ciphertext: _passwordCtrl.text.codeUnits)
              : existing.password,
          url: _urlCtrl.text,
          notes: _notesCtrl.text.isNotEmpty ? _notesCtrl.text : null,
          totpSecret: _hasTotp ? EncryptedBlob(nonce: List.filled(12, 0), ciphertext: _totpSecretCtrl.text.codeUnits) : null,
          totpConfig: totpConfig,
          tags: _tags,
          customFields: entryCustomFields,
          attachments: entryAttachments,
          favorite: _favorite,
          createdAt: existing.createdAt,
          updatedAt: now,
          passwordChangedAt: existing.passwordChangedAt,
          history: [...existing.history, ...history],
        );
        vault.updateEntry(updated);
      }
    } else {
      final entry = Entry(
        id: id,
        tier: _tier,
        entryKind: _kind,
        title: _titleCtrl.text,
        emoji: _emoji,
        bgColor: _bgColor,
        username: _usernameCtrl.text,
        password: EncryptedBlob(nonce: List.filled(12, 0), ciphertext: _passwordCtrl.text.codeUnits),
        url: _urlCtrl.text,
        notes: _notesCtrl.text.isNotEmpty ? _notesCtrl.text : null,
        totpSecret: _hasTotp ? EncryptedBlob(nonce: List.filled(12, 0), ciphertext: _totpSecretCtrl.text.codeUnits) : null,
        totpConfig: totpConfig,
        tags: _tags,
        customFields: entryCustomFields,
        attachments: entryAttachments,
        favorite: _favorite,
        createdAt: now,
        updatedAt: now,
      );
      vault.addEntry(entry);
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.editId != null;
    final meta = _kindMeta[_kind]!;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Entry' : 'New Entry',
            style: AppTypography.textTheme.displaySmall),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text('Save', style: AppTypography.textTheme.labelLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Details', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Title *'),
                validator: (v) => v == null || v.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: _emoji,
                      decoration: const InputDecoration(labelText: 'Emoji / Icon'),
                      onChanged: (v) => setState(() => _emoji = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 48, height: 48,
                    decoration: BoxDecoration(
                      color: _colorFromHex(_bgColor) ?? AppColors.charcoalSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(_emoji ?? '?', style: const TextStyle(fontSize: 24)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Background Color', style: AppTypography.textTheme.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: _bgColors.map((h) => GestureDetector(
                  onTap: () => setState(() => _bgColor = h),
                  child: Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                      color: _colorFromHex(h) ?? AppColors.charcoalSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: _bgColor == h
                          ? Border.all(color: AppColors.copperSecurity, width: 2.5)
                          : Border.all(color: AppColors.outlineVariant, width: 1),
                    ),
                    child: _bgColor == h
                        ? const Icon(Icons.check, color: Colors.white, size: 18)
                        : null,
                  ),
                )).toList(),
              ),
              if (meta.showUsername) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _usernameCtrl,
                  decoration: InputDecoration(labelText: meta.usernameLabel),
                ),
              ],
              if (meta.showPassword) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: !_generatePassword,
                  decoration: InputDecoration(
                    labelText: meta.passwordLabel,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(_generatePassword ? Icons.shuffle : Icons.lock_outline,
                              color: AppColors.copperSecurity),
                          onPressed: () => setState(() => _generatePassword = !_generatePassword),
                          tooltip: 'Generate password',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (meta.showUrl) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _urlCtrl,
                  decoration: const InputDecoration(labelText: 'URL'),
                  keyboardType: TextInputType.url,
                ),
              ],
              if (meta.showNotes) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
                  maxLines: 3,
                ),
              ],
              const SizedBox(height: 24),
              Text('Custom Fields', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              ..._customFields.asMap().entries.map((entry) {
                final i = entry.key;
                final f = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: f.kind == CustomFieldType.boolean
                            ? Row(
                                children: [
                                  Expanded(child: Text(f.label, style: AppTypography.textTheme.bodyMedium)),
                                  MithradSwitch(
                                    value: f.value == 'true',
                                    onChanged: (v) => setState(() => _customFields[i] = (id: f.id, label: f.label, kind: f.kind, value: v ? 'true' : 'false')),
                                  ),
                                ],
                              )
                            : TextFormField(
                                initialValue: f.value,
                                decoration: InputDecoration(
                                  labelText: f.label,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: BorderSide(color: AppColors.outlineVariant),
                                  ),
                                ),
                                obscureText: f.kind == CustomFieldType.hidden,
                                onChanged: (v) => setState(() => _customFields[i] = (id: f.id, label: f.label, kind: f.kind, value: v)),
                              ),
                      ),
                      IconButton(
                        icon: Icon(Icons.remove_circle_outline, color: AppColors.error, size: 20),
                        onPressed: () => setState(() => _customFields.removeAt(i)),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Custom Field'),
                onPressed: _addCustomField,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: BorderSide(color: AppColors.outlineVariant),
                ),
              ),
              const SizedBox(height: 24),
              Text('Attachments', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              if (_attachments.isNotEmpty)
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _attachments.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      final a = _attachments[i];
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: FutureBuilder<Uint8List?>(
                              future: context.read<VaultProvider>().decryptAttachment(a.localPath),
                              builder: (ctx, snapshot) {
                                if (snapshot.connectionState != ConnectionState.done) {
                                  return Container(
                                    width: 100, height: 100,
                                    color: AppColors.charcoalSoft,
                                    child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                  );
                                }
                                final bytes = snapshot.data;
                                if (bytes == null) {
                                  return Container(
                                    width: 100, height: 100,
                                    decoration: BoxDecoration(
                                      color: AppColors.charcoalSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(Icons.broken_image, color: AppColors.onSurfaceVariant),
                                  );
                                }
                                return Image.memory(
                                  bytes,
                                  width: 100,
                                  height: 100,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 100, height: 100,
                                    decoration: BoxDecoration(
                                      color: AppColors.charcoalSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                child: Icon(Icons.broken_image, color: AppColors.onSurfaceVariant),
                                  ),
                                );
                              },
                            ),
                          ),
                          Positioned(
                            top: 4, right: 4,
                            child: GestureDetector(
                              onTap: () => setState(() => _attachments.removeAt(i)),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.error,
                                  shape: BoxShape.circle,
                                ),
                                padding: const EdgeInsets.all(2),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                )
              else
                Text('No attachments', style: AppTypography.textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                )),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Add Image'),
                onPressed: _pickAttachment,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: BorderSide(color: AppColors.outlineVariant),
                ),
              ),
              const SizedBox(height: 24),
              Text('TOTP', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('Enable TOTP', style: AppTypography.textTheme.bodySmall),
                  const Spacer(),
                  Switch(
                    value: _hasTotp,
                    onChanged: (v) => setState(() => _hasTotp = v),
                    activeTrackColor: AppColors.copperSecurity,
                  ),
                ],
              ),
              if (_hasTotp) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _totpSecretCtrl,
                  decoration: const InputDecoration(labelText: 'TOTP Secret Key'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Kind', style: AppTypography.textTheme.bodySmall),
                    const Spacer(),
                    DropdownButton<TotpKind>(
                      value: _totpKind,
                      dropdownColor: AppColors.surfaceContainer,
                      items: TotpKind.values.map((k) => DropdownMenuItem(
                        value: k,
                        child: Text(k.name.toUpperCase(), style: AppTypography.textTheme.labelSmall),
                      )).toList(),
                      onChanged: (v) => setState(() => _totpKind = v!),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Digits', style: AppTypography.textTheme.bodySmall),
                    const Spacer(),
                    DropdownButton<int>(
                      value: _totpDigits,
                      dropdownColor: AppColors.surfaceContainer,
                      items: [6, 8].map((d) => DropdownMenuItem(
                        value: d,
                        child: Text('$d', style: AppTypography.textTheme.labelSmall),
                      )).toList(),
                      onChanged: (v) => setState(() => _totpDigits = v!),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Period (s)', style: AppTypography.textTheme.bodySmall),
                    const Spacer(),
                    DropdownButton<int>(
                      value: _totpPeriod,
                      dropdownColor: AppColors.surfaceContainer,
                      items: [30, 60].map((p) => DropdownMenuItem(
                        value: p,
                        child: Text('$p', style: AppTypography.textTheme.labelSmall),
                      )).toList(),
                      onChanged: (v) => setState(() => _totpPeriod = v!),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Algorithm', style: AppTypography.textTheme.bodySmall),
                    const Spacer(),
                    DropdownButton<String>(
                      value: _totpAlgorithm,
                      dropdownColor: AppColors.surfaceContainer,
                      items: ['SHA1', 'SHA256', 'SHA512'].map((a) => DropdownMenuItem(
                        value: a,
                        child: Text(a, style: AppTypography.textTheme.labelSmall),
                      )).toList(),
                      onChanged: (v) => setState(() => _totpAlgorithm = v!),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Text('Tags', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _tagCtrl,
                      decoration: const InputDecoration(labelText: 'Add tag'),
                      onFieldSubmitted: (v) {
                        if (v.trim().isNotEmpty && !_tags.contains(v.trim())) {
                          setState(() => _tags.add(v.trim()));
                          _tagCtrl.clear();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, color: AppColors.copperSecurity),
                    onPressed: () {
                      final v = _tagCtrl.text;
                      if (v.trim().isNotEmpty && !_tags.contains(v.trim())) {
                        setState(() => _tags.add(v.trim()));
                        _tagCtrl.clear();
                      }
                    },
                  ),
                ],
              ),
              if (_tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _tags.map((tag) => Chip(
                    label: Text(tag, style: AppTypography.textTheme.labelSmall),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => setState(() => _tags.remove(tag)),
                    backgroundColor: AppColors.copperSecurity.withValues(alpha: 0.15),
                    deleteIconColor: AppColors.copperSecurity,
                    side: BorderSide.none,
                  )).toList(),
                ),
              ],
              const SizedBox(height: 24),
              Text('Classification', style: AppTypography.textTheme.bodyLarge?.copyWith(
                color: AppColors.copperSecurity,
              )),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('Entry Kind', style: AppTypography.textTheme.bodySmall),
                  const Spacer(),
                  DropdownButton<EntryKind>(
                    value: _kind,
                    dropdownColor: AppColors.surfaceContainer,
                    items: EntryKind.values.map((k) => DropdownMenuItem(
                      value: k,
                      child: Text(k.label, style: AppTypography.textTheme.labelSmall),
                    )).toList(),
                    onChanged: isEdit ? null : (v) { if (v != null) _onKindChanged(v); },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('Security Tier', style: AppTypography.textTheme.bodySmall),
                  const Spacer(),
                  DropdownButton<Tier>(
                    value: _tier,
                    dropdownColor: AppColors.surfaceContainer,
                    items: Tier.values.map((t) => DropdownMenuItem(
                      value: t,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8, height: 8,
                            decoration: BoxDecoration(
                              color: switch (t) {
                                Tier.low => AppColors.error,
                                Tier.mid => AppColors.copperSecurity,
                                Tier.high => AppColors.secondary,
                              },
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(t.label, style: AppTypography.textTheme.labelSmall),
                        ],
                      ),
                    )).toList(),
                    onChanged: (v) => setState(() => _tier = v!),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('Favorite', style: AppTypography.textTheme.bodySmall),
                  const Spacer(),
                  Switch(
                    value: _favorite,
                    onChanged: (v) => setState(() => _favorite = v),
                    activeTrackColor: AppColors.copperSecurity,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MithradSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const MithradSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: AppColors.copperSecurity,
    );
  }
}
