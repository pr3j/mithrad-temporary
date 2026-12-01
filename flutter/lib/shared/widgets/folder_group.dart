import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../vault/models/entry.dart';
import 'mithrad_card.dart';

class FolderGroup extends StatefulWidget {
  final String folderName;
  final List<Entry> entries;
  final Widget Function(Entry entry) entryBuilder;

  const FolderGroup({
    super.key,
    required this.folderName,
    required this.entries,
    required this.entryBuilder,
  });

  @override
  State<FolderGroup> createState() => _FolderGroupState();
}

class _FolderGroupState extends State<FolderGroup> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MithradCard(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.folder_outlined, color: AppColors.copperSecurity),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.folderName,
                          style: AppTypography.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          )),
                      Text('${widget.entries.length} entries',
                          style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          )),
                    ],
                  ),
                ),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  color: AppColors.outline,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          ...widget.entries.map((e) => Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: widget.entryBuilder(e),
          )),
      ],
    );
  }
}
