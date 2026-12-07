import 'package:flutter/material.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../data/animal_card_repository.dart';

/// Окно «Новая запись здоровья». Закрывается с результатом true, если запись сохранена.
class HealthRecordSheet extends StatefulWidget {
  const HealthRecordSheet({
    super.key,
    required this.repo,
    required this.animalId,
  });

  final AnimalCardRepository repo;
  final int animalId;

  @override
  State<HealthRecordSheet> createState() => _HealthRecordSheetState();
}

class _HealthRecordSheetState extends State<HealthRecordSheet> {
  final _title = TextEditingController();
  final _result = TextEditingController();
  final _note = TextEditingController();

  bool _saving = false;
  String? _error;

  bool get _valid => _title.text.trim().isNotEmpty;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.addHealthRecord(
        animalId: widget.animalId,
        title: _title.text.trim(),
        result: _result.text.trim(),
        note: _note.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Не удалось сохранить запись. Попробуйте ещё раз.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _result.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
              'Новая запись здоровья',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.green800,
              ),
            ),
            const SizedBox(height: 18),
            _Field(
              label: 'Название*',
              hint: 'Например: Плановый осмотр',
              controller: _title,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            _Field(
              label: 'Результат',
              hint: 'Например: Без замечаний',
              controller: _result,
            ),
            const SizedBox(height: 14),
            _Field(
              label: 'Заметки',
              hint: 'Дополнительные детали',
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
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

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
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: AppColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.green200, width: 1.5),
          ),
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            textCapitalization: TextCapitalization.sentences,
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
      ],
    );
  }
}
