import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/scan_repository.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _repo = ScanRepository();
  final _input = TextEditingController();

  // Контроллер камеры создаётся заново при каждом включении и уничтожается при выключении.
  // Так камера не «залипает» после того, как поверх открывали карточку или переключали вкладку.
  MobileScannerController? _camera;
  late final AnimationController _lineAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  bool _tabVisible = true; // экран сейчас на виду (вкладка выбрана)
  bool _appActive = true; // приложение на переднем плане
  bool _paused = false; // открыта карточка животного поверх сканера

  bool _busy = false;
  bool _torchOn = false;
  String? _error;

  String? _lastCode;
  DateTime? _lastCodeAt;

  bool get _wantCamera => _tabVisible && _appActive && !_paused;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // IndexedStack отключает TickerMode у невыбранных вкладок — по нему понимаем, что экран скрыт
    final visible = TickerMode.of(context);
    if (visible != _tabVisible) {
      _tabVisible = visible;
      if (!visible) {
        _torchOn = false;
      } else if (_paused) {
        // Экран снова на виду, а карточка животного закрыта. Ждать ответа от push нельзя:
        // если карточку убрали не кнопкой «назад» (например, нажали вкладку «Штрихкод»
        // в нижнем меню), go_router его не завершает, и сканер навсегда оставался бы
        // «занятым» с выключенной камерой.
        _paused = false;
        _busy = false;
        _lastCode = null;
      }
    }
    // setState внутри didChangeDependencies нельзя — откладываем на конец кадра
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      _syncCamera();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncCamera();
  }

  /// Включает камеру (новый контроллер) или выключает (контроллер уничтожается).
  void _syncCamera() {
    if (!mounted) return;
    final want = _wantCamera;

    if (want && _camera == null) {
      setState(
        () => _camera = MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
        ),
      );
    } else if (!want && _camera != null) {
      final old = _camera!;
      setState(() {
        _camera = null;
        _torchOn = false;
      });
      // уничтожаем после того, как виджет камеры убран из дерева
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old.dispose();
      });
    }
  }

  Future<void> _toggleTorch() async {
    final cam = _camera;
    if (cam == null) return;
    try {
      await cam.toggleTorch();
      if (mounted) setState(() => _torchOn = !_torchOn);
    } catch (_) {
      _snack('Не удалось включить фонарик.');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy || _paused || !mounted) return;

    String? code;
    for (final b in capture.barcodes) {
      final v = b.rawValue?.trim();
      if (v != null && v.isNotEmpty) {
        code = v;
        break;
      }
    }
    if (code == null) return;

    // одну и ту же бирку подряд не обрабатываем несколько секунд
    final now = DateTime.now();
    if (code == _lastCode &&
        _lastCodeAt != null &&
        now.difference(_lastCodeAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastCode = code;
    _lastCodeAt = now;

    _input.text = code;
    _find(fromCamera: true);
  }

  Future<void> _find({bool fromCamera = false}) async {
    final code = _input.text.trim();
    if (code.isEmpty || _busy) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await _repo.find(code);
      if (!mounted) return;

      if (result.isFound) {
        HapticFeedback.mediumImpact();
        // _busy остаётся true, пока открыта карточка, — иначе камера успеет поймать ещё одну бирку
        _paused = true;
        _syncCamera();

        // карточка открывается внутри вкладки «Штрихкод» — «назад» возвращает к сканеру
        await context.push('/scan/animal/${result.animal!.id}');

        if (!mounted) return;
        // обычный возврат кнопкой «назад»; если карточку закрыли иначе — всё уже сброшено
        // в didChangeDependencies, и этот код ничего не ломает
        _paused = false;
        _lastCode =
            null; // после возвращения ту же бирку можно сканировать снова
        setState(() => _busy = false);
        _syncCamera();
        return;
      }

      final message = result.candidates > 1
          ? 'Найдено несколько животных (${result.candidates}). Введите номер бирки полностью.'
          : 'Животное с номером «$code» не найдено в вашем стаде.';
      setState(() => _error = message);
      if (fromCamera) HapticFeedback.heavyImpact();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Не удалось выполнить поиск. Проверьте соединение.',
        );
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lineAnim.dispose();
    _input.dispose();
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.green100, AppColors.neutral50],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Сканер бирки',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green900,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Быстрый доступ к карточке животного',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 18),
              _buildCamera(),
              const SizedBox(height: 18),
              const Text(
                'Бирка грязная или не читается?\nВведите номер вручную.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Номер бирки',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 8),
              _buildInput(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.errorText,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              PrimaryButton(
                title: 'Найти животное',
                icon: Icons.search,
                loading: _busy,
                onPressed: _input.text.trim().isEmpty ? null : _find,
              ),
              const SizedBox(height: 18),
              const _OrDivider(text: 'или проверьте всё стадо'),
              const SizedBox(height: 18),
              _HerdRoundButton(
                onTap: () => _snack('Обход стада появится позже.'),
              ), // TODO: режим обхода стада
              const SizedBox(height: 14),
              const _TipCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInput() {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _error != null ? AppColors.errorText : AppColors.neutral200,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _find(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.neutral900,
              ),
              decoration: const InputDecoration.collapsed(
                hintText: 'KZ 02 0000 0007',
                hintStyle: TextStyle(
                  color: AppColors.neutral400,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.keyboard_outlined,
            size: 22,
            color: AppColors.neutral400,
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Камера ─────────────────────────

  Widget _buildCamera() {
    final cam = _camera;

    return AspectRatio(
      aspectRatio: 1.4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: cam == null
            ? _buildCameraStack(null, null)
            : ValueListenableBuilder<MobileScannerState>(
                valueListenable: cam,
                builder: (context, state, _) => _buildCameraStack(cam, state),
              ),
      ),
    );
  }

  /// cam == null — камера выключена (другая вкладка, открыта карточка, приложение свёрнуто).
  Widget _buildCameraStack(
    MobileScannerController? cam,
    MobileScannerState? state,
  ) {
    final unavailable = state?.error != null;
    final running = (state?.isRunning ?? false) && !unavailable;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AppColors.green900),
        if (cam != null)
          MobileScanner(
            // новый ключ на каждый контроллер — виджет не пытается переиспользовать старое состояние
            key: ObjectKey(cam),
            controller: cam,
            onDetect: _onDetect,
            fit: BoxFit.cover,
            // свою заглушку рисуем ниже, поэтому стандартную прячем
            errorBuilder: (context, error, [child]) => const SizedBox.shrink(),
          ),
        if (unavailable)
          const _CameraUnavailable()
        else ...[
          // затемнение снизу — чтобы подсказка читалась на любом фоне
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x99000000)],
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, c) {
              final frame = Rect.fromCenter(
                center: Offset(c.maxWidth / 2, c.maxHeight * 0.46),
                width: c.maxWidth * 0.58,
                height: c.maxHeight * 0.47,
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _FramePainter(frame)),
                  ),
                  AnimatedBuilder(
                    animation: _lineAnim,
                    builder: (_, __) => Positioned(
                      left: frame.left + 10,
                      width: frame.width - 20,
                      top:
                          frame.top +
                          10 +
                          (frame.height - 22) * _lineAnim.value,
                      child: Container(
                        height: 2,
                        decoration: BoxDecoration(
                          color: AppColors.green200,
                          borderRadius: BorderRadius.circular(2),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.green200.withAlpha(150),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Positioned(
            left: 12,
            right: 12,
            bottom: 14,
            child: Text(
              'Наведите камеру на штрихкод бирки',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
        Positioned(
          left: 12,
          top: 12,
          child: _DarkChip(
            text: running ? 'КАМЕРА ВКЛЮЧЕНА' : 'КАМЕРА ВЫКЛЮЧЕНА',
          ),
        ),
        Positioned(
          right: 12,
          top: 12,
          child: GestureDetector(
            onTap: running ? _toggleTorch : null,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _torchOn
                    ? AppColors.green200
                    : Colors.black.withAlpha(110),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _torchOn ? Icons.flashlight_on : Icons.flashlight_on_outlined,
                size: 19,
                color: _torchOn ? AppColors.green900 : Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DarkChip extends StatelessWidget {
  const _DarkChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(110),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.green800, AppColors.green900],
        ),
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_off_outlined, size: 34, color: Colors.white),
          SizedBox(height: 10),
          Text(
            'Камера недоступна',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Разрешите доступ к камере в настройках телефона или введите номер бирки вручную.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: Color(0xCCFFFFFF),
            ),
          ),
        ],
      ),
    );
  }
}

/// Четыре белых угла рамки наведения.
class _FramePainter extends CustomPainter {
  _FramePainter(this.rect);

  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    const len = 26.0;
    const r = 16.0;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    final path = Path()
      // левый верхний
      ..moveTo(rect.left, rect.top + len)
      ..lineTo(rect.left, rect.top + r)
      ..arcToPoint(
        Offset(rect.left + r, rect.top),
        radius: const Radius.circular(r),
      )
      ..lineTo(rect.left + len, rect.top)
      // правый верхний
      ..moveTo(rect.right - len, rect.top)
      ..lineTo(rect.right - r, rect.top)
      ..arcToPoint(
        Offset(rect.right, rect.top + r),
        radius: const Radius.circular(r),
      )
      ..lineTo(rect.right, rect.top + len)
      // правый нижний
      ..moveTo(rect.right, rect.bottom - len)
      ..lineTo(rect.right, rect.bottom - r)
      ..arcToPoint(
        Offset(rect.right - r, rect.bottom),
        radius: const Radius.circular(r),
      )
      ..lineTo(rect.right - len, rect.bottom)
      // левый нижний
      ..moveTo(rect.left + len, rect.bottom)
      ..lineTo(rect.left + r, rect.bottom)
      ..arcToPoint(
        Offset(rect.left, rect.bottom - r),
        radius: const Radius.circular(r),
      )
      ..lineTo(rect.left, rect.bottom - len);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) => old.rect != rect;
}

// ───────────────────────── Нижняя часть ─────────────────────────

class _OrDivider extends StatelessWidget {
  const _OrDivider({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(height: 1, color: AppColors.neutral200)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral600,
            ),
          ),
        ),
        const Expanded(child: Divider(height: 1, color: AppColors.neutral200)),
      ],
    );
  }
}

class _HerdRoundButton extends StatelessWidget {
  const _HerdRoundButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.green100,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.green200, width: 1.5),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(AppIcons.qr_code, size: 18, color: AppColors.green700),
            SizedBox(width: 10),
            Text(
              'Обход стада',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.green800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.green100,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.assignment_turned_in_outlined,
            size: 22,
            color: AppColors.green700,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Сканируйте бирки по очереди. TortTulik сверит стадо, здоровье и ближайшие вакцинации.',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: AppColors.green800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
