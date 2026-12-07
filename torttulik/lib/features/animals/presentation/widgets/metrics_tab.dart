import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/animal_details.dart';
import '../../domain/weight_series.dart';

BoxDecoration _card() => BoxDecoration(
      color: AppColors.neutral0,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.neutral200),
      boxShadow: [
        BoxShadow(color: AppColors.green900.withAlpha(14), blurRadius: 18, offset: const Offset(0, 8)),
      ],
    );

/// Вкладка «Показатели»: текущий вес, график по месяцам и история взвешиваний.
class MetricsTab extends StatefulWidget {
  const MetricsTab({super.key, required this.weights, this.fallbackKg});

  final List<WeightRecord> weights;

  /// last_weight_kg из карточки — на случай, если списка замеров нет.
  final double? fallbackKg;

  @override
  State<MetricsTab> createState() => _MetricsTabState();
}

class _MetricsTabState extends State<MetricsTab> {
  static const _periods = [(4, '4 месяца'), (6, '6 месяцев'), (12, 'Год')];

  int _months = 4;

  @override
  Widget build(BuildContext context) {
    final series = WeightSeries(widget.weights, fallbackKg: widget.fallbackKg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Показатели', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.green800)),
        const SizedBox(height: 2),
        const Text('Вес и динамика животного',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
        const SizedBox(height: 14),
        _CurrentWeightCard(series: series),
        const SizedBox(height: 16),
        if (series.isEmpty)
          const _EmptyWeights()
        else ...[
          _PeriodRow(
            periods: _periods,
            selected: _months,
            onSelect: (m) => setState(() => _months = m),
          ),
          const SizedBox(height: 14),
          _ChartCard(bars: series.bars(_months)),
          const SizedBox(height: 14),
          _HistoryCard(rows: series.history(_months)),
        ],
      ],
    );
  }
}

// ───────────────────────── Текущий вес ─────────────────────────

class _CurrentWeightCard extends StatelessWidget {
  const _CurrentWeightCard({required this.series});

  final WeightSeries series;

  @override
  Widget build(BuildContext context) {
    final current = series.current;
    final delta = series.delta;
    final percent = series.deltaPercent;
    final range = series.deltaRange;

    String? summary;
    if (delta != null && range != null) {
      summary = '${fmtDeltaKg(delta)} $range${percent == null ? '' : ' · ${fmtPercent(percent)}'}';
    } else if (current != null && !series.isEmpty) {
      summary = 'Пока одно измерение — динамики нет';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Текущий вес',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.neutral600)),
              if (delta != null) _DeltaChip(delta: delta),
            ],
          ),
          const SizedBox(height: 14),
          if (current == null)
            const Text('Нет данных',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.neutral400))
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(fmtWeightNumber(current),
                    style: const TextStyle(
                      fontSize: 56,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      color: AppColors.green900,
                    )),
                const SizedBox(width: 8),
                const Text('кг',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.neutral600)),
              ],
            ),
          if (summary != null) ...[
            const SizedBox(height: 14),
            Text(summary, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
            const SizedBox(height: 2),
            const Text('По данным взвешиваний',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
          ],
        ],
      ),
    );
  }
}

class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.delta});

  final double delta;

  @override
  Widget build(BuildContext context) {
    final rounded = (delta * 10).round() / 10;
    final (fg, bg, icon) = rounded > 0
        ? (AppColors.successText, AppColors.successBg, Icons.north_east)
        : rounded < 0
            ? (AppColors.errorText, AppColors.errorBg, Icons.south_east)
            : (AppColors.neutral600, AppColors.neutral100, Icons.east);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(fmtDeltaKg(delta), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: fg)),
        ],
      ),
    );
  }
}

// ───────────────────────── Период ─────────────────────────

class _PeriodRow extends StatelessWidget {
  const _PeriodRow({required this.periods, required this.selected, required this.onSelect});

  final List<(int, String)> periods;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (months, label) in periods) ...[
          GestureDetector(
            onTap: () => onSelect(months),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected == months ? AppColors.green700 : AppColors.neutral0,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: selected == months ? AppColors.green700 : AppColors.neutral200),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected == months ? Colors.white : AppColors.neutral600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );
  }
}

// ───────────────────────── График ─────────────────────────

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.bars});

  final List<MonthBar> bars;

  static const _barAreaHeight = 96.0;

  @override
  Widget build(BuildContext context) {
    final scale = WeightSeries.scaleMax(bars);
    final dense = bars.length > 6; // «Год» — 12 столбцов, всё мельче
    final gap = dense ? 4.0 : 10.0;
    final textSize = dense ? 9.5 : 11.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Вес, кг — ${WeightSeries.rangeTitle(bars)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.neutral900)),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < bars.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: _BarColumn(
                    bar: bars[i],
                    count: bars.length,
                    scale: scale,
                    areaHeight: _barAreaHeight,
                    textSize: textSize,
                    highlighted: i == bars.length - 1,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Text('Единая шкала от 0 до ${fmtWeightNumber(scale)} кг.',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
          const SizedBox(height: 2),
          const Text('Показан последний замер за каждый месяц.',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
        ],
      ),
    );
  }
}

class _BarColumn extends StatelessWidget {
  const _BarColumn({
    required this.bar,
    required this.count,
    required this.scale,
    required this.areaHeight,
    required this.textSize,
    required this.highlighted,
  });

  final MonthBar bar;
  final int count;
  final double scale;
  final double areaHeight;
  final double textSize;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final kg = bar.kg;
    final double height = kg == null ? 4.0 : (kg / scale * areaHeight).clamp(4.0, areaHeight).toDouble();

    final Color barColor = kg == null
        ? AppColors.neutral100
        : highlighted
            ? AppColors.green700
            : AppColors.green100;

    return Column(
      children: [
        Text(
          kg == null ? '—' : fmtWeightNumber(kg),
          maxLines: 1,
          style: TextStyle(
            fontSize: textSize,
            fontWeight: FontWeight.w800,
            color: kg == null
                ? AppColors.neutral400
                : highlighted
                    ? AppColors.green800
                    : AppColors.green700,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: areaHeight,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              height: height,
              width: double.infinity,
              decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(count > 6 ? 6 : 10)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          bar.label(count),
          maxLines: 1,
          style: TextStyle(fontSize: textSize, fontWeight: FontWeight.w500, color: AppColors.neutral600),
        ),
      ],
    );
  }
}

// ───────────────────────── История ─────────────────────────

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.rows});

  final List<HistoryRow> rows;

  @override
  Widget build(BuildContext context) {
    final labels = WeightSeries.historyLabels(rows);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('История взвешиваний',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.neutral900)),
              Text(recordsCountText(rows.length),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('За выбранный период замеров нет',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.neutral600)),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              const Divider(height: 1, color: AppColors.neutral200),
              _HistoryTile(label: labels[i], row: rows[i]),
            ],
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.label, required this.row});

  final String label;
  final HistoryRow row;

  @override
  Widget build(BuildContext context) {
    final delta = row.delta;
    final rounded = delta == null ? null : (delta * 10).round() / 10;

    final Color deltaColor = rounded == null
        ? AppColors.neutral400
        : rounded > 0
            ? AppColors.successText
            : rounded < 0
                ? AppColors.errorText
                : AppColors.neutral600;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.neutral600)),
          ),
          Text(fmtKg(row.kg),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.neutral900)),
          SizedBox(
            width: 64,
            child: Text(
              delta == null ? '—' : fmtDeltaKg(delta),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: deltaColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyWeights extends StatelessWidget {
  const _EmptyWeights();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: const Text(
        'Взвешиваний пока нет. Нажмите «Добавить измерение», чтобы записать первый вес.',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.neutral600),
      ),
    );
  }
}
