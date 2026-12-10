import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/farm_widgets/farm_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/domain/profile_data.dart' show KatoRegion;
import '../data/farm_repository.dart';
import '../domain/farm_passport.dart';

/// Результат экрана: что произошло с хозяйством.
enum FarmEditResult { saved, deleted }

/// Редактирование хозяйства; без [farm] — создание нового.
/// Закрывается с [FarmEditResult] (или null, если ничего не меняли).
class FarmEditScreen extends StatefulWidget {
  const FarmEditScreen({super.key, this.farm});

  final FarmPassport? farm;

  @override
  State<FarmEditScreen> createState() => _FarmEditScreenState();
}

class _FarmEditScreenState extends State<FarmEditScreen> {
  final _repo = FarmRepository();

  late final _name = TextEditingController(text: widget.farm?.name ?? '');
  late final _description = TextEditingController(
    text: widget.farm?.description ?? '',
  );
  String? _typeCode;
  String? _katoCode;

  List<KatoRegion> _regions = const [];
  bool _saving = false;
  bool _deleting = false;
  String? _nameError;

  bool get _busy => _saving || _deleting;
  bool get _isCreate => widget.farm == null;

  @override
  void initState() {
    super.initState();
    _typeCode = widget.farm?.typeCode;
    _katoCode = widget.farm?.katoCode;
    _loadRegions();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _loadRegions() async {
    try {
      final r = await _repo.regions();
      if (mounted) setState(() => _regions = r);
    } catch (_) {}
  }

  String? get _typeLabel {
    for (final t in FarmType.all) {
      if (t.code == _typeCode) return t.label;
    }
    return null;
  }

  /// Название региона по коду: совпадают первые 2 цифры; пока справочник грузится — прежнее название.
  String? get _regionName {
    final code = _katoCode;
    if (code != null && code.length >= 2) {
      final prefix = code.substring(0, 2);
      for (final r in _regions) {
        if (r.code.startsWith(prefix)) return r.name;
      }
    }
    return code == widget.farm?.katoCode ? widget.farm?.regionName : null;
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _errorText(ApiException e, String fallback) {
    if (e.statusCode == 404 || e.statusCode == 405) {
      return 'Сервер пока не поддерживает это действие.';
    }
    return e.message.isEmpty ? fallback : e.message;
  }

  /// Выбор из списка в нижнем листе. Возвращает значение выбранного пункта.
  Future<String?> _pick({
    required String title,
    required List<(String value, String label)> options,
    String? selected,
  }) {
    FocusScope.of(context).unfocus();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: AppColors.neutral200),
                  itemBuilder: (_, i) {
                    final (value, label) = options[i];
                    final isSel = value == selected;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(ctx).pop(value),
                      child: SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: isSel
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: AppColors.neutral900,
                                ),
                              ),
                            ),
                            if (isSel)
                              const Icon(
                                Icons.check_rounded,
                                size: 22,
                                color: AppColors.green800,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickType() async {
    final v = await _pick(
      title: 'Тип хозяйства',
      options: [for (final t in FarmType.all) (t.code, t.label)],
      selected: _typeCode,
    );
    if (v != null && mounted) setState(() => _typeCode = v);
  }

  Future<void> _pickRegion() async {
    if (_regions.isEmpty) {
      _snack('Справочник регионов ещё не загрузился.');
      _loadRegions();
      return;
    }
    final current = _katoCode != null && _katoCode!.length >= 2
        ? _katoCode!.substring(0, 2)
        : null;
    final v = await _pick(
      title: 'Регион / округ',
      options: [for (final r in _regions) (r.code, r.name)],
      selected: _regions
          .where((r) => current != null && r.code.startsWith(current))
          .firstOrNull
          ?.code,
    );
    if (v != null && mounted) setState(() => _katoCode = v);
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _nameError = 'Введите название хозяйства');
      return;
    }
    final id = widget.farm?.id;
    if (!_isCreate && id == null) {
      _snack('Не удалось определить хозяйство.');
      return;
    }

    setState(() => _saving = true);
    try {
      if (_isCreate) {
        await _repo.create(
          name: name,
          typeCode: _typeCode,
          katoCode: _katoCode,
          description: _description.text.trim(),
        );
      } else {
        await _repo.update(
          id: id!,
          name: name,
          typeCode: _typeCode,
          katoCode: _katoCode,
          description: _description.text.trim(),
        );
      }
      FarmScope.instance.load(force: true); // обновить карусель хозяйств
      if (mounted) context.pop(FarmEditResult.saved);
    } on ApiException catch (e) {
      _snack(
        _errorText(
          e,
          _isCreate
              ? 'Не удалось создать хозяйство.'
              : 'Не удалось сохранить изменения.',
        ),
      );
    } catch (_) {
      _snack(
        _isCreate
            ? 'Не удалось создать хозяйство.'
            : 'Не удалось сохранить изменения.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (_busy) return;
    final id = widget.farm?.id;
    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Удалить хозяйство?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: Text(
          'Хозяйство «${widget.farm?.name ?? ''}» будет удалено. Это действие нельзя отменить.',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.neutral600,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Отмена',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.neutral600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Удалить',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await _repo.delete(id);
      FarmScope.instance.load(force: true);
      if (mounted) context.pop(FarmEditResult.deleted);
    } on ApiException catch (e) {
      _snack(_errorText(e, 'Не удалось удалить хозяйство.'));
    } catch (_) {
      _snack('Не удалось удалить хозяйство.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.green50,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.neutral50, AppColors.green50],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 20, 12),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(
                        Icons.arrow_back,
                        color: AppColors.neutral900,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _isCreate
                                  ? 'Новое хозяйство'
                                  : 'Редактировать хозяйство',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppColors.green800,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          if (!_isCreate)
                            Text(
                              widget.farm!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.neutral600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    _Label('Название хозяйства'),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [LengthLimitingTextInputFormatter(120)],
                      onChanged: (_) {
                        if (_nameError != null)
                          setState(() => _nameError = null);
                      },
                      cursorColor: AppColors.green800,
                      style: _valueStyle,
                      decoration: _decoration(
                        hint: 'КХ "Азат"',
                        error: _nameError,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _Label('Тип хозяйства'),
                    _SelectField(
                      value: _typeLabel,
                      hint: 'Выбрать тип',
                      onTap: _pickType,
                    ),
                    const SizedBox(height: 18),
                    _Label('Регион / округ'),
                    _SelectField(
                      value: _regionName,
                      hint: 'Выбрать регион',
                      onTap: _pickRegion,
                    ),
                    const SizedBox(height: 18),
                    _Label('Описание / адрес'),
                    TextField(
                      controller: _description,
                      minLines: 5,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [LengthLimitingTextInputFormatter(500)],
                      cursorColor: AppColors.green800,
                      style: _valueStyle,
                      decoration: _decoration(hint: 'Краткое описание...'),
                    ),
                    const SizedBox(height: 28),
                    GestureDetector(
                      onTap: _busy ? null : _save,
                      child: Container(
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.green800,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isCreate ? 'Создать хозяйство' : 'Сохранить',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_isCreate)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: GestureDetector(
                    onTap: _busy ? null : _delete,
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.errorBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.errorText.withAlpha(120),
                        ),
                      ),
                      child: _deleting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AppColors.errorText,
                              ),
                            )
                          : const Text(
                              'Удалить хозяйство',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.errorText,
                              ),
                            ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Поля ─────────────────────────

const _valueStyle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: AppColors.neutral900,
);

OutlineInputBorder _border(Color c) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(16),
  borderSide: BorderSide(color: c),
);

InputDecoration _decoration({String? hint, String? error}) => InputDecoration(
  isDense: true,
  filled: true,
  fillColor: AppColors.neutral0,
  hintText: hint,
  hintStyle: const TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.neutral400,
  ),
  errorText: error,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
  border: _border(AppColors.green200),
  enabledBorder: _border(AppColors.green200),
  focusedBorder: _border(AppColors.green700),
  errorBorder: _border(AppColors.errorText),
  focusedErrorBorder: _border(AppColors.errorText),
);

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.neutral600,
        ),
      ),
    );
  }
}

class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.value,
    required this.hint,
    required this.onTap,
  });

  final String? value;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.green200),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value ?? hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: value == null
                    ? const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.neutral400,
                      )
                    : _valueStyle,
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 24,
              color: AppColors.neutral900,
            ),
          ],
        ),
      ),
    );
  }
}
