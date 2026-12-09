import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../data/farm_repository.dart';
import '../domain/farm_list_item.dart';
import '../domain/pen.dart';

/// Что передаём на экран: хозяйство и (при редактировании) сам загон.
class PenFormArgs {
  const PenFormArgs({required this.farm, this.pen});

  final FarmListItem farm;
  final Pen? pen;
}

/// Что произошло на экране загона.
enum PenFormResult { saved, deleted }

/// «Новый загон» / «Редактировать загон». Закрывается с [PenFormResult] (или null — без изменений).
class PenFormScreen extends StatefulWidget {
  const PenFormScreen({super.key, required this.args});

  final PenFormArgs args;

  @override
  State<PenFormScreen> createState() => _PenFormScreenState();
}

class _PenFormScreenState extends State<PenFormScreen> {
  final _repo = FarmRepository();

  late final _name = TextEditingController(text: widget.args.pen?.name ?? '');
  late final _capacity = TextEditingController(
    text: widget.args.pen?.capacity?.toString() ?? '',
  );
  late final _description = TextEditingController(
    text: widget.args.pen?.description ?? '',
  );

  bool _saving = false;
  bool _deleting = false;
  String? _nameError;
  String? _capacityError;

  bool get _isCreate => widget.args.pen == null;
  bool get _busy => _saving || _deleting;

  @override
  void dispose() {
    _name.dispose();
    _capacity.dispose();
    _description.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    final name = _name.text.trim();
    final capText = _capacity.text.trim();
    final cap = int.tryParse(capText);

    String? nameErr;
    String? capErr;
    if (name.length < 2) nameErr = 'Введите название загона';
    if (capText.isNotEmpty && (cap == null || cap < 1))
      capErr = 'Вместимость — число больше нуля';
    setState(() {
      _nameError = nameErr;
      _capacityError = capErr;
    });
    if (nameErr != null || capErr != null) return;

    final farmId = widget.args.farm.id;
    if (farmId == null) {
      _snack('Не удалось определить хозяйство.');
      return;
    }

    setState(() => _saving = true);
    try {
      final description = _description.text.trim();
      if (_isCreate) {
        await _repo.createPen(
          farmId: farmId,
          name: name,
          capacity: cap,
          description: description,
        );
      } else {
        final id = widget.args.pen!.id;
        if (id == null) throw ApiException('Не удалось определить загон.');
        await _repo.updatePen(
          id: id,
          name: name,
          capacity: cap,
          description: description,
        );
      }
      if (mounted) context.pop(PenFormResult.saved);
    } on ApiException catch (e) {
      final unsupported = e.statusCode == 404 || e.statusCode == 405;
      _snack(
        unsupported ? 'Сервер пока не поддерживает это действие.' : e.message,
      );
    } catch (_) {
      _snack('Не удалось сохранить загон.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = widget.args.pen?.id;
    if (_busy || id == null) return;

    final pen = widget.args.pen!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Удалить загон?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: Text(
          pen.occupied > 0
              ? 'В загоне «${pen.name}» сейчас ${pen.occupied} животных. Загон будет удалён, это действие нельзя отменить.'
              : 'Загон «${pen.name}» будет удалён. Это действие нельзя отменить.',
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
      await _repo.deletePen(id);
      if (mounted) context.pop(PenFormResult.deleted);
    } on ApiException catch (e) {
      final unsupported = e.statusCode == 404 || e.statusCode == 405;
      _snack(
        unsupported ? 'Сервер пока не поддерживает это действие.' : e.message,
      );
    } catch (_) {
      _snack('Не удалось удалить загон.');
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
                padding: const EdgeInsets.fromLTRB(8, 30, 20, 8),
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
                      child: Text(
                        _isCreate ? 'Новый загон' : 'Редактировать загон',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    const _Label('Название хозяйства'),
                    _ReadOnlyField(value: widget.args.farm.name),
                    const SizedBox(height: 18),
                    const _Label('Название / номер загона'),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      onChanged: (_) {
                        if (_nameError != null)
                          setState(() => _nameError = null);
                      },
                      cursorColor: AppColors.green800,
                      style: _valueStyle,
                      decoration: _decoration(
                        hint: 'Например: Южно-Западный загон',
                        error: _nameError,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _Label('Вместимость'),
                    TextField(
                      controller: _capacity,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(5),
                      ],
                      onChanged: (_) {
                        if (_capacityError != null)
                          setState(() => _capacityError = null);
                      },
                      cursorColor: AppColors.green800,
                      style: _valueStyle,
                      decoration: _decoration(
                        hint: 'Например: 128',
                        error: _capacityError,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _Label('Описание / адрес'),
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
                          color: AppColors.green600,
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
                                _isCreate ? 'Создать загон' : 'Сохранить',
                                style: const TextStyle(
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
                              'Удалить загон',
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

/// Поле только для чтения (хозяйство нельзя сменить при создании загона).
class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      width: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.green100.withAlpha(150),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.green200),
      ),
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.neutral600,
        ),
      ),
    );
  }
}
