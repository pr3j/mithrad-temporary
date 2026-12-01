import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/providers/vault_provider.dart';
import '../../vault/recovery_layers.dart';

/// Setup side of the "forgot password" flow (see forgot_password_screen.dart
/// for the recovery side). Add any mix of questions, alternate passwords,
/// and patterns, then choose how many of them need to be answered
/// correctly — matching the spec: "99 layer of question and 99 passwords
/// and 99 patterns and whatever user selects."
class RecoveryLayersSetupScreen extends StatefulWidget {
  const RecoveryLayersSetupScreen({super.key});

  @override
  State<RecoveryLayersSetupScreen> createState() => _RecoveryLayersSetupScreenState();
}

class _LayerDraft {
  RecoveryLayerType type;
  final TextEditingController promptController;
  final TextEditingController answerController;
  _LayerDraft(this.type)
      : promptController = TextEditingController(),
        answerController = TextEditingController();
}

class _RecoveryLayersSetupScreenState extends State<RecoveryLayersSetupScreen> {
  final List<_LayerDraft> _drafts = [];
  int _threshold = 1;
  bool _loading = true;
  bool _configured = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.promptController.dispose();
      d.answerController.dispose();
    }
    super.dispose();
  }

  Future<void> _checkStatus() async {
    final vault = context.read<VaultProvider>();
    final blob = await vault.loadRecoveryLayers();
    if (!mounted) return;
    setState(() {
      _configured = blob != null;
      _loading = false;
    });
  }

  void _addLayer(RecoveryLayerType type) {
    setState(() {
      _drafts.add(_LayerDraft(type));
      if (_threshold > _drafts.length) _threshold = _drafts.length;
    });
  }

  void _removeLayer(int index) {
    setState(() {
      _drafts[index].promptController.dispose();
      _drafts[index].answerController.dispose();
      _drafts.removeAt(index);
      if (_threshold > _drafts.length) _threshold = _drafts.length.clamp(1, 999);
    });
  }

  Future<void> _save() async {
    final valid = _drafts.where((d) => d.promptController.text.trim().isNotEmpty && d.answerController.text.isNotEmpty).toList();
    if (valid.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least 2 complete layers')),
      );
      return;
    }
    setState(() => _saving = true);
    final vault = context.read<VaultProvider>();
    final ok = await vault.setupRecoveryLayers(
      layerInputs: [
        for (final d in valid)
          (type: d.type, prompt: d.promptController.text.trim(), answer: d.answerController.text),
      ],
      threshold: _threshold.clamp(1, valid.length),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Recovery layers saved' : 'Failed to save — unlock the real vault first')),
    );
    if (ok) await _checkStatus();
  }

  Future<void> _clear() async {
    await context.read<VaultProvider>().clearRecoveryLayers();
    await _checkStatus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Forgot Password Setup', style: AppTypography.textTheme.displaySmall)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: ListView(
                children: [
                  if (_configured)
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline, color: AppColors.success),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Recovery is already configured. Saving new layers below replaces it.',
                              style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Text(
                    'Add questions, alternate passwords, or patterns. '
                    'You\'ll choose how many need to be answered correctly '
                    'to recover — doesn\'t have to be all of them.',
                    style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < _drafts.length; i++) ...[
                    _DraftCard(
                      draft: _drafts[i],
                      onRemove: () => _removeLayer(i),
                      onTypeChanged: (t) => setState(() => _drafts[i].type = t),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _addLayer(RecoveryLayerType.question),
                        icon: const Icon(Icons.help_outline, size: 16),
                        label: const Text('Add Question'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _addLayer(RecoveryLayerType.password),
                        icon: const Icon(Icons.key_outlined, size: 16),
                        label: const Text('Add Password'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _addLayer(RecoveryLayerType.pattern),
                        icon: const Icon(Icons.pattern_outlined, size: 16),
                        label: const Text('Add Pattern'),
                      ),
                    ],
                  ),
                  if (_drafts.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    MithradCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Need $_threshold of ${_drafts.length} to recover', style: AppTypography.textTheme.bodyMedium),
                            Slider(
                              value: _threshold.toDouble().clamp(1, _drafts.length.toDouble()),
                              min: 1, max: _drafts.length.toDouble(),
                              divisions: _drafts.length > 1 ? _drafts.length - 1 : 1,
                              activeColor: AppColors.copperSecurity,
                              onChanged: (v) => setState(() => _threshold = v.round()),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Save Recovery Layers'),
                      ),
                    ),
                  ],
                  if (_configured) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _clear,
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                        child: const Text('Turn off recovery'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  final _LayerDraft draft;
  final VoidCallback onRemove;
  final ValueChanged<RecoveryLayerType> onTypeChanged;

  const _DraftCard({required this.draft, required this.onRemove, required this.onTypeChanged});

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<RecoveryLayerType>(
                    segments: const [
                      ButtonSegment(value: RecoveryLayerType.question, label: Text('Question')),
                      ButtonSegment(value: RecoveryLayerType.password, label: Text('Password')),
                      ButtonSegment(value: RecoveryLayerType.pattern, label: Text('Pattern')),
                    ],
                    selected: {draft.type},
                    onSelectionChanged: (s) => onTypeChanged(s.first),
                  ),
                ),
                IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onRemove),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: draft.promptController,
              decoration: const InputDecoration(hintText: 'Prompt (e.g. "First pet\'s name?")'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: draft.answerController,
              obscureText: draft.type == RecoveryLayerType.password,
              decoration: const InputDecoration(hintText: 'Answer'),
            ),
          ],
        ),
      ),
    );
  }
}
