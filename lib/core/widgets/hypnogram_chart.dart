import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uyku/core/theme/app_motion.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_shadows.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/utils/formatters.dart';

/// Hipnogramın bir satırı (yukarıdan aşağı: Uyanık, REM, Hafif, Derin).
@immutable
class HypnogramRow {
  const HypnogramRow({required this.label, required this.color});

  final String label;
  final Color color;
}

/// Dakika dakika evre grafiği. [minutes]'un her öğesi [rows] içindeki satır
/// sırasıdır; `null` bilinmeyen dakika (çizilmez). Renk dışında satır
/// etiketi ikinci ipucudur. İlk açılışta soldan açılır (`chartMorph`).
///
/// [tooltipFor] verilirse dokunma/sürükleme o dakikanın etiketini `lift`
/// gölgeli espresso balonda gösterir.
class HypnogramChart extends StatefulWidget {
  const HypnogramChart({
    required this.rows,
    required this.minutes,
    required this.start,
    required this.semanticLabel,
    this.tooltipFor,
    super.key,
  });

  final List<HypnogramRow> rows;
  final List<int?> minutes;

  /// İlk dakikanın saati (eksen etiketleri).
  final DateTime start;
  final String semanticLabel;
  final String Function(int minute)? tooltipFor;

  @override
  State<HypnogramChart> createState() => _HypnogramChartState();
}

class _HypnogramChartState extends State<HypnogramChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: AppMotion.chartMorph,
  );
  int? _selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _reveal.value = 1;
    } else if (!_reveal.isAnimating && _reveal.value == 0) {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void _select(Offset local, double width) {
    final n = widget.minutes.length;
    if (n == 0 || width <= 0) return;
    final i = (local.dx / width * n).floor().clamp(0, n - 1);
    if (i != _selected) setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final n = widget.minutes.length;
    final end = widget.start.add(Duration(minutes: n));
    final mid = widget.start.add(Duration(minutes: n ~/ 2));
    final axis = text.navLabel.copyWith(color: colors.textSecondary);
    final interactive = widget.tooltipFor != null;
    final height = AppSizes.hypnogramRow * widget.rows.length;

    return Semantics(
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final r in widget.rows)
                    SizedBox(
                      height: AppSizes.hypnogramRow,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(r.label, style: axis),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final width = c.maxWidth;
                    final sel = _selected;
                    final chart = AnimatedBuilder(
                      animation: _reveal,
                      builder: (context, _) => CustomPaint(
                        size: Size(width, height),
                        painter: _HypnogramPainter(
                          rows: widget.rows,
                          minutes: widget.minutes,
                          progress: AppMotion.entranceCurve.transform(
                            _reveal.value,
                          ),
                          guide: colors.outline,
                          selected: sel,
                          selectedColor: colors.textPrimary,
                        ),
                      ),
                    );
                    if (!interactive) return chart;
                    final tipLeft = sel == null || n == 0
                        ? 0.0
                        : (sel + 0.5) / n * width;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _select(d.localPosition, width),
                      onHorizontalDragStart: (d) =>
                          _select(d.localPosition, width),
                      onHorizontalDragUpdate: (d) =>
                          _select(d.localPosition, width),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          chart,
                          if (sel != null)
                            Positioned(
                              left: tipLeft,
                              top: 0,
                              child: FractionalTranslation(
                                translation: Offset(
                                  // Kenarlarda balon grafiğin içinde kalsın.
                                  tipLeft < width * 0.2
                                      ? 0
                                      : tipLeft > width * 0.8
                                      ? -1
                                      : -0.5,
                                  -1.1,
                                ),
                                child: IgnorePointer(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.smPlus,
                                      vertical: AppSpacing.xsPlus,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.espresso,
                                      borderRadius: AppRadius.mdAll,
                                      boxShadow: AppShadows.lift,
                                    ),
                                    child: Text(
                                      widget.tooltipFor!(sel),
                                      maxLines: 1,
                                      style: text.tileLabel.copyWith(
                                        color: colors.onEspresso,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(formatClockOf(widget.start), style: axis),
              const Spacer(),
              Text(formatClockOf(mid), style: axis),
              const Spacer(),
              Text(formatClockOf(end), style: axis),
            ],
          ),
        ],
      ),
    );
  }
}

class _HypnogramPainter extends CustomPainter {
  _HypnogramPainter({
    required this.rows,
    required this.minutes,
    required this.progress,
    required this.guide,
    required this.selected,
    required this.selectedColor,
  });

  final List<HypnogramRow> rows;
  final List<int?> minutes;
  final double progress;
  final Color guide;
  final int? selected;
  final Color selectedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final n = minutes.length;
    if (n == 0 || rows.isEmpty) return;
    final rowH = size.height / rows.length;
    final blockH = rowH * AppSizes.hypnogramBlock;
    final step = size.width / n;
    final guidePaint = Paint()
      ..color = guide
      ..strokeWidth = 1;

    // Satır kılavuzları.
    for (var r = 0; r < rows.length; r++) {
      final y = rowH * (r + 0.5);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guidePaint);
    }

    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));

    // Ardışık aynı satır dakikaları tek blok; satır değişiminde ince bağ.
    int? prevRow;
    var i = 0;
    while (i < n) {
      final row = minutes[i];
      if (row == null || row < 0 || row >= rows.length) {
        prevRow = null;
        i++;
        continue;
      }
      final startI = i;
      while (i < n && minutes[i] == row) {
        i++;
      }
      final x0 = startI * step;
      final x1 = i * step;
      final cy = rowH * (row + 0.5);
      if (prevRow != null && prevRow != row) {
        final py = rowH * (prevRow + 0.5);
        canvas.drawLine(Offset(x0, py), Offset(x0, cy), guidePaint);
      }
      final rect = Rect.fromLTRB(x0, cy - blockH / 2, x1, cy + blockH / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.circular(math.min(blockH / 2, rect.width / 2)),
        ),
        Paint()..color = rows[row].color,
      );
      prevRow = row;
    }
    canvas.restore();

    final sel = selected;
    if (sel != null && sel < n) {
      final x = (sel + 0.5) * step;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = selectedColor
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_HypnogramPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.minutes != minutes ||
      old.rows != rows ||
      old.guide != guide;
}

/// Dakikalık hareket sayıları çubuk grafiği; `-1` (bilinmiyor) boş kalır.
class MovementBarsChart extends StatelessWidget {
  const MovementBarsChart({
    required this.counts,
    required this.color,
    required this.semanticLabel,
    super.key,
  });

  final List<int> counts;
  final Color color;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        height: AppSizes.movementChart,
        width: double.infinity,
        child: CustomPaint(
          painter: _BarsPainter(
            counts: counts,
            color: color,
            base: context.colors.outline,
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.counts, required this.color, required this.base});

  final List<int> counts;
  final Color color;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final n = counts.length;
    if (n == 0) return;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = base
        ..strokeWidth = 1,
    );
    final peak = counts.fold<int>(1, math.max);
    // Uç değerler grafiği ezmesin: karekök ölçek.
    final scale = size.height / math.sqrt(peak);
    final step = size.width / n;
    final paint = Paint()..color = color;
    for (var i = 0; i < n; i++) {
      final c = counts[i];
      if (c <= 0) continue;
      final h = math.max(1, math.sqrt(c) * scale).toDouble();
      canvas.drawRect(
        Rect.fromLTWH(i * step, size.height - h, math.max(step, 1), h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.counts != counts || old.color != color || old.base != base;
}
