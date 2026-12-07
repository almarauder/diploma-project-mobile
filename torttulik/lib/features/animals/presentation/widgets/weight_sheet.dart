import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../data/animal_card_repository.dart';
import '../../domain/weight_series.dart';

/// Окно «Новое измерение веса». Закрывается с результатом true, если замер сохранён.
class WeightSheet extends StatefulWidget {
  const WeightSheet({super.key, required this.repo, required this.animalId});

  final AnimalCardRepository repo;
  final int animalId;

  @override
  State<WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<WeightSheet> {
  final _weight = TextEditingController();
  final _note = TextEditingController();

  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  /// Вес из поля: принимает и «420.5», и «420,5».
  double? get _kg => double.tryParse(_weight.text.trim().replaceAll(',', '.'));

  bool get _valid {
    final v = _kg;
    return v != null && v > 0 && v <= 3000;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(
            ctx,
          ).colorScheme.copyWith(primary: AppColors.green700),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final kg = _kg;
    if (kg == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.addWeight(
        animalId: widget.animalId,
        kg: kg,
        date: _date,
        note: _note.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Не удалось сохранить измерение. Попробуйте ещё раз.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _weight.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entered = _weight.text.trim().isNotEmpty;
    final tooBig = _kg != null && _kg! > 3000;

    return Padding(
      // поднимаем окно над клавиатурой
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Новое измерение',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.green800,
              ),
            ),
            const SizedBox(height: 18),
            _Field(
              label: 'Вес*',
              hint: 'Например: 420',
              suffix: 'кг',
              controller: _weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              formatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              onChanged: (_) => setState(() {}),
              autofocus: true,
            ),
            if (entered && !_valid)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tooBig
                      ? 'Вес не может быть больше 3000 кг'
                      : 'Введите вес числом, например 420 или 420,5',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.errorText,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            const Text(
              'Дата замера',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral600,
              ),
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.neutral0,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.green200, width: 1.5),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        fmtLongDate(_date),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.neutral900,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                      color: AppColors.green700,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _Field(
              label: 'Заметка',
              hint: 'Например: после выпаса',
              controller: _note,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.errorText,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            PrimaryButton(
              title: 'Сохранить',
              showArrow: false,
              loading: _saving,
              onPressed: _valid ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    this.onChanged,
    this.suffix,
    this.keyboardType,
    this.formatters,
    this.autofocus = false,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.neutral600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.green200, width: 1.5),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  autofocus: autofocus,
                  keyboardType: keyboardType,
                  inputFormatters: formatters,
                  textCapitalization: keyboardType == null
                      ? TextCapitalization.sentences
                      : TextCapitalization.none,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.neutral900,
                  ),
                  decoration: InputDecoration.collapsed(
                    hintText: hint,
                    hintStyle: const TextStyle(
                      color: AppColors.neutral400,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (suffix != null)
                Text(
                  suffix!,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.neutral600,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
