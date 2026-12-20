import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/chat_attachment.dart';

IconData _iconFor(ChatAttachment f) {
  if (f.isImage) return Icons.image_outlined;
  return switch (f.ext) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'xlsx' || 'csv' => Icons.table_chart_outlined,
    'docx' || 'txt' => Icons.description_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

enum _Source { camera, gallery, file }

/// Выбор вложений: камера, галерея или файл. Сам следит за лимитами (5 файлов, 10 МБ каждый).
class AttachmentPicker {
  AttachmentPicker._();

  static void _snack(BuildContext context, String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Возвращает новые файлы (может быть пусто). [alreadyHave] — сколько уже прикреплено.
  static Future<List<ChatAttachment>> pick(
    BuildContext context, {
    required int alreadyHave,
  }) async {
    final remaining = ChatAttachment.maxFiles - alreadyHave;
    if (remaining <= 0) {
      _snack(
        context,
        'Можно прикрепить не больше ${ChatAttachment.maxFiles} файлов.',
      );
      return const [];
    }

    final source = await showModalBottomSheet<_Source>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _SourceSheet(),
    );
    if (source == null) return const [];

    final picked = <ChatAttachment>[];
    try {
      switch (source) {
        case _Source.camera:
          final x = await ImagePicker().pickImage(
            source: ImageSource.camera,
            maxWidth: 1600,
            imageQuality: 82,
          );
          if (x != null) picked.add(await _fromPath(x.path, x.name));
        case _Source.gallery:
          final list = await ImagePicker().pickMultiImage(
            maxWidth: 1600,
            imageQuality: 82,
          );
          for (final x in list) {
            picked.add(await _fromPath(x.path, x.name));
          }
        case _Source.file:
          final r = await FilePicker.platform.pickFiles(
            allowMultiple: true,
            type: FileType.custom,
            allowedExtensions: ChatAttachment.extensions,
          );
          if (r != null) {
            for (final f in r.files) {
              final p = f.path;
              if (p != null)
                picked.add(ChatAttachment(name: f.name, path: p, size: f.size));
            }
          }
      }
    } on PlatformException catch (e) {
      final text = switch (e.code) {
        'camera_access_denied' =>
          'Нет доступа к камере. Разрешите его в настройках телефона.',
        'photo_access_denied' =>
          'Нет доступа к фотографиям. Разрешите его в настройках телефона.',
        'channel-error' =>
          'Модуль выбора файлов не подключён. Остановите приложение и запустите заново (не Hot Reload).',
        _ => 'Не удалось получить файл (${e.code}).',
      };
      _snack(context, text);
      return const [];
    } catch (_) {
      _snack(context, 'Не удалось получить файл.');
      return const [];
    }

    // лимиты: размер каждого файла и общее число
    final ok = <ChatAttachment>[];
    var tooBig = 0;
    for (final f in picked) {
      if (f.size > ChatAttachment.maxBytes) {
        tooBig++;
      } else {
        ok.add(f);
      }
    }
    if (tooBig > 0) {
      _snack(
        context,
        'Файл больше ${ChatAttachment.maxBytes ~/ (1024 * 1024)} МБ не прикреплён.',
      );
    }
    if (ok.length > remaining) {
      _snack(
        context,
        'Прикреплено только $remaining: максимум ${ChatAttachment.maxFiles} файлов.',
      );
      return ok.take(remaining).toList();
    }
    return ok;
  }

  static Future<ChatAttachment> _fromPath(String path, String name) async {
    final size = await File(path).length();
    return ChatAttachment(
      name: name.isEmpty ? path.split('/').last : name,
      path: path,
      size: size,
    );
  }
}

class _SourceSheet extends StatelessWidget {
  const _SourceSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.neutral200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            _Tile(
              icon: const AppIcon(
                AppIcons.camera,
                size: 20,
                color: AppColors.green700,
              ),
              title: 'Сделать снимок',
              onTap: () => Navigator.pop(context, _Source.camera),
            ),
            _Tile(
              icon: const Icon(
                Icons.photo_library_outlined,
                size: 22,
                color: AppColors.green700,
              ),
              title: 'Фото из галереи',
              onTap: () => Navigator.pop(context, _Source.gallery),
            ),
            _Tile(
              icon: const Icon(
                Icons.folder_open_outlined,
                size: 22,
                color: AppColors.green700,
              ),
              title: 'Файл (PDF, Word, Excel, txt, csv)',
              onTap: () => Navigator.pop(context, _Source.file),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'До 5 файлов, каждый не больше 10 МБ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.onTap});

  final Widget icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.green50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: icon,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.neutral900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Полоса прикреплённых файлов над полем ввода: пока файл грузится — крутится индикатор,
/// при ошибке — красная плашка с «Повторить», у каждого есть кнопка «убрать».
class AttachmentStrip extends StatelessWidget {
  const AttachmentStrip({
    super.key,
    required this.files,
    required this.onRemove,
    required this.onRetry,
  });

  final List<ChatAttachment> files;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: files.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final f = files[i];
          final failed = f.error != null;
          return Container(
            width: 190,
            padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
            decoration: BoxDecoration(
              color: failed ? AppColors.errorBg : AppColors.neutral0,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: failed
                    ? AppColors.errorText.withAlpha(90)
                    : AppColors.green200,
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 44,
                    height: 44,
                    color: AppColors.green50,
                    alignment: Alignment.center,
                    child: f.uploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppColors.green700,
                            ),
                          )
                        : f.isImage
                        ? Image.file(
                            File(f.path),
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              _iconFor(f),
                              size: 22,
                              color: AppColors.green700,
                            ),
                          )
                        : Icon(
                            _iconFor(f),
                            size: 22,
                            color: AppColors.green700,
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.neutral900,
                        ),
                      ),
                      if (failed)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onRetry(i),
                          child: Text(
                            '${f.error} · Повторить',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.errorText,
                            ),
                          ),
                        )
                      else
                        Text(
                          f.uploading ? 'Загрузка…' : f.sizeText,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.neutral600,
                          ),
                        ),
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onRemove(i),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.neutral600,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Файлы внутри сообщения пользователя (светлые плашки на зелёном фоне).
class AttachmentChips extends StatelessWidget {
  const AttachmentChips({super.key, required this.files});

  final List<ChatAttachment> files;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final f in files)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(40),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_iconFor(f), size: 16, color: Colors.white),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
