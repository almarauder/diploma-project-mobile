import 'package:flutter/material.dart';

import '../../../../core/farm_widgets/farm_scope.dart';
import '../../../../core/theme/app_colors.dart';
import 'farm_summary_card.dart';

/// Карусель хозяйств: свайп влево/вправо меняет выбранное хозяйство для всего приложения.
///
/// Пока список хозяйств не загрузился (или оно одно и ничего не выбрать) — показывает [fallback].
class FarmCarousel extends StatefulWidget {
  const FarmCarousel({super.key, required this.fallback, this.onTap});

  /// Карточка из данных главного экрана — показывается, пока карусель не готова.
  final Widget fallback;

  /// Нажатие на карточку (открыть паспорт хозяйства).
  final VoidCallback? onTap;

  /// Высота карточки. Если у тебя другой размер шрифтов — подправь.
  static const cardHeight = 252.0;

  @override
  State<FarmCarousel> createState() => _FarmCarouselState();
}

class _FarmCarouselState extends State<FarmCarousel> {
  final _scope = FarmScope.instance;
  late PageController _controller = PageController(
    initialPage: _scope.selectedIndex,
  );

  @override
  void initState() {
    super.initState();
    _scope.addListener(_syncPage);
    _scope.load(); // список хозяйств (если ещё не загружен)
  }

  @override
  void dispose() {
    _scope.removeListener(_syncPage);
    _controller.dispose();
    super.dispose();
  }

  /// Хозяйство выбрали где-то ещё (или список обновился) — переводим карусель на него.
  void _syncPage() {
    if (!mounted || !_controller.hasClients) return;
    final target = _scope.selectedIndex;
    final current = (_controller.page ?? target.toDouble()).round();
    if (current != target && target < _scope.farms.length) {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  /// Просвет между карточками = 2 × _gap.
  static const _gap = 8.0;

  /// Текущее (дробное) положение карусели.
  double get _pageValue {
    if (_controller.hasClients && _controller.position.haveDimensions) {
      return _controller.page ?? _controller.initialPage.toDouble();
    }
    return _controller.initialPage.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scope,
      builder: (context, _) {
        final farms = _scope.farms;
        if (farms.isEmpty) return widget.fallback;

        return Column(
          children: [
            SizedBox(
              height: FarmCarousel.cardHeight,
              // Растягиваем PageView на _gap за края: карточка остаётся своей ширины,
              // а между соседними страницами получается просвет 2×_gap.
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -_gap,
                    right: -_gap,
                    top: 0,
                    bottom: 0,
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: farms.length,
                      onPageChanged: (i) {
                        final id = farms[i].id;
                        if (id != null) _scope.select(id);
                      },
                      itemBuilder: (context, i) {
                        final f = farms[i];
                        return AnimatedBuilder(
                          animation: _controller,
                          builder: (context, child) {
                            // 0 — карточка по центру, 1 — полностью ушла в сторону
                            final d = (_pageValue - i).abs().clamp(0.0, 1.0);
                            return Opacity(
                              opacity: 1 - 0.45 * d,
                              child: Transform.scale(
                                scale: 1 - 0.08 * d,
                                child: child,
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _gap,
                            ),
                            child: GestureDetector(
                              onTap: widget.onTap,
                              child: FarmSummaryCard(
                                name: f.name,
                                region: f.regionName ?? '',
                                total: f.total,
                                bySpecies: {
                                  for (final s in f.species) s.label: s.count,
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (farms.length > 1) ...[
              const SizedBox(height: 10),
              _Dots(count: farms.length, index: _scope.selectedIndex),
            ],
          ],
        );
      },
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? AppColors.green700 : AppColors.green200,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
