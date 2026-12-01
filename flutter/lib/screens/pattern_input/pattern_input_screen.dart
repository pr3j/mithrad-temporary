import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

class PatternInputScreen extends StatefulWidget {
  final bool isSetup;
  final void Function(List<int> pattern)? onPatternSet;

  const PatternInputScreen({super.key, this.isSetup = false, this.onPatternSet});

  @override
  State<PatternInputScreen> createState() => _PatternInputScreenState();
}

class _PatternInputScreenState extends State<PatternInputScreen> {
  final List<int> _pattern = [];
  String _status = 'Draw a pattern';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSetup ? 'Set Pattern' : 'Unlock with Pattern',
            style: AppTypography.textTheme.displaySmall),
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(_status, style: AppTypography.textTheme.bodyMedium?.copyWith(
            color: AppColors.onSurfaceVariant,
          )),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 300,
              height: 300,
              child: CustomPaint(
                painter: _PatternPainter(_pattern),
                child: GestureDetector(
                  onPanUpdate: (details) {
                    final rect = const Offset(0, 0) & const Size(300, 300);
                    final pos = details.localPosition;
                    if (!rect.contains(pos)) return;
                    final col = (pos.dx / 100).floor();
                    final row = (pos.dy / 100).floor();
                    if (col < 0 || col > 2 || row < 0 || row > 2) return;
                    final idx = row * 3 + col;
                    if (!_pattern.contains(idx)) {
                      setState(() => _pattern.add(idx));
                    }
                  },
                  onPanEnd: (_) => _finishPattern(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextButton(
            onPressed: () => setState(() => _pattern.clear()),
            child: Text('Clear', style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant,
            )),
          ),
        ],
      ),
    );
  }

  void _finishPattern() {
    if (_pattern.length < 4) {
      setState(() {
        _status = 'Pattern too short (min 4 nodes)';
        _pattern.clear();
      });
      return;
    }
    if (widget.isSetup && widget.onPatternSet != null) {
      widget.onPatternSet!(List.from(_pattern));
      Navigator.pop(context);
    } else {
      Navigator.pop(context, List<int>.from(_pattern));
    }
  }
}

class _PatternPainter extends CustomPainter {
  final List<int> selected;

  _PatternPainter(this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    final cellSize = size.width / 3;
    final paint = Paint()
      ..color = AppColors.copperSecurity
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..color = AppColors.copperSecurity.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;

    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        final center = Offset(c * cellSize + cellSize / 2, r * cellSize + cellSize / 2);
        final idx = r * 3 + c;
        if (selected.contains(idx)) {
          canvas.drawCircle(center, 18, fillPaint);
        }
        canvas.drawCircle(center, 18, paint);
      }
    }

    if (selected.length > 1) {
      final linePaint = Paint()
        ..color = AppColors.copperSecurity
        ..strokeWidth = 3;
      for (var i = 1; i < selected.length; i++) {
        final prev = _nodeCenter(selected[i - 1], cellSize);
        final curr = _nodeCenter(selected[i], cellSize);
        canvas.drawLine(prev, curr, linePaint);
      }
    }
  }

  Offset _nodeCenter(int idx, double cellSize) {
    final r = idx ~/ 3;
    final c = idx % 3;
    return Offset(c * cellSize + cellSize / 2, r * cellSize + cellSize / 2);
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) => old.selected != selected;
}
