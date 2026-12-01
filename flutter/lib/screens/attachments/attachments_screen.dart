import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

class AttachmentsScreen extends StatefulWidget {
  final String entryId;

  const AttachmentsScreen({super.key, required this.entryId});

  @override
  State<AttachmentsScreen> createState() => _AttachmentsScreenState();
}

class _AttachmentsScreenState extends State<AttachmentsScreen> {
  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final entry = vault.allEntries.where((e) => e.id == widget.entryId).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text('Attachments', style: AppTypography.textTheme.displaySmall),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add attachment',
            onPressed: () {},
          ),
        ],
      ),
      body: entry == null || entry.attachments.isEmpty
          ? const Center(child: Text('No attachments'))
          : ListView.builder(
              padding: const EdgeInsets.all(24),
              itemCount: entry.attachments.length,
              itemBuilder: (_, i) {
                final att = entry.attachments[i];
                return _AttachmentItem(attachment: att, vault: vault, entryId: widget.entryId);
              },
            ),
    );
  }
}

class _AttachmentItem extends StatelessWidget {
  final Attachment attachment;
  final VaultProvider vault;
  final String entryId;

  const _AttachmentItem({required this.attachment, required this.vault, required this.entryId});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(_iconForMime(attachment.mimeType), color: AppColors.copperSecurity),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(attachment.filename, style: AppTypography.textTheme.bodyMedium),
                    Text(_formatSize(attachment.size),
                        style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        )),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.download_outlined, color: AppColors.copperSecurity),
                tooltip: 'Download',
                onPressed: () {},
              ),
              IconButton(
                icon: Icon(Icons.delete_outline, color: AppColors.error),
                tooltip: 'Delete',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForMime(String mime) {
    if (mime.startsWith('image/')) return Icons.image_outlined;
    if (mime.startsWith('text/')) return Icons.text_snippet_outlined;
    if (mime.startsWith('application/pdf')) return Icons.picture_as_pdf_outlined;
    return Icons.attachment_outlined;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
