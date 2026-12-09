import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/animal.dart';
import '../domain/animal_details.dart';

/// Экспорт карточки животного в PDF.
///
/// Нужны пакеты `pdf` и `printing` и шрифты Roboto в assets/fonts/
/// (стандартные шрифты PDF не умеют кириллицу).
class AnimalPdf {
  AnimalPdf._();

  // цвета в духе приложения
  static const _green = PdfColor.fromInt(0xFF1E5F3F);
  static const _greenSoft = PdfColor.fromInt(0xFFE3EEDF);
  static const _text = PdfColor.fromInt(0xFF1A1F1B);
  static const _gray = PdfColor.fromInt(0xFF6B736C);
  static const _line = PdfColor.fromInt(0xFFD9E2D6);
  static const _red = PdfColor.fromInt(0xFFB3261E);
  static const _amber = PdfColor.fromInt(0xFF9A6700);

  static pw.Font? _regular;
  static pw.Font? _bold;

  static Future<void> _loadFonts() async {
    _regular ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    _bold ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
  }

  /// Собирает PDF и открывает системное окно «Поделиться / Сохранить / Печать».
  static Future<void> share(AnimalDetails d) async {
    final bytes = await build(d);
    final safe = d.passportNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9А-Яа-яЁё_-]+'),
      '_',
    );
    await Printing.sharePdf(bytes: bytes, filename: 'animal_$safe.pdf');
  }

  static Future<Uint8List> build(AnimalDetails d) async {
    await _loadFonts();
    final photo = await _loadPhoto(d.photoUrl);

    if (photo != null) {
      try {
        return await _render(d, photo);
      } catch (_) {
        // фото оказалось в неподдерживаемом формате — делаем PDF без него
      }
    }
    return _render(d, null);
  }

  /// Фото по ссылке; только JPEG/PNG (другие форматы PDF не принимает). Не вышло — без фото.
  static Future<Uint8List?> _loadPhoto(String? url) async {
    if (url == null || url.isEmpty) return null;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      final r = await http.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200 || r.bodyBytes.length < 4) return null;
      final b = r.bodyBytes;
      final isJpeg = b[0] == 0xFF && b[1] == 0xD8;
      final isPng = b[0] == 0x89 && b[1] == 0x50;
      return (isJpeg || isPng) ? b : null;
    } catch (_) {
      return null;
    }
  }

  // ───────────────────────── Вёрстка ─────────────────────────

  static String _date(DateTime? d) => d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static String _kg(double v) {
    final r = (v * 10).round() / 10;
    return r == r.roundToDouble()
        ? '${r.toInt()} кг'
        : '${r.toStringAsFixed(1).replaceAll('.', ',')} кг';
  }

  static String _orDash(String? s) =>
      (s == null || s.trim().isEmpty) ? '—' : s.trim();

  static Future<Uint8List> _render(
    AnimalDetails d,
    Uint8List? photoBytes,
  ) async {
    final doc = pw.Document(
      title: 'Паспорт животного ${d.passportNumber}',
      author: 'TortTulik',
    );
    final now = DateTime.now();

    final statusColor = switch (d.status) {
      AnimalStatus.healthy => _green,
      AnimalStatus.sick => _red,
      AnimalStatus.needsVaccination => _amber,
    };

    // последние взвешивания сверху
    final weights = [...d.weights]
      ..sort(
        (a, b) => (b.measuredAt ?? DateTime(1970)).compareTo(
          a.measuredAt ?? DateTime(1970),
        ),
      );
    const maxWeights = 40;

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 44),
          theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
        ),
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Сформировано в TortTulik · ${_date(now)}',
                style: const pw.TextStyle(fontSize: 8, color: _gray),
              ),
              pw.Text(
                'Стр. ${ctx.pageNumber} из ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _gray),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // ── Шапка ──
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'TortTulik',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: _green,
                ),
              ),
              pw.Text(
                'Паспорт животного',
                style: const pw.TextStyle(fontSize: 10, color: _gray),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(color: _green, thickness: 1.5),
          pw.SizedBox(height: 14),

          // ── Кто это ──
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (photoBytes != null) ...[
                pw.ClipRRect(
                  horizontalRadius: 10,
                  verticalRadius: 10,
                  child: pw.Image(
                    pw.MemoryImage(photoBytes),
                    width: 92,
                    height: 110,
                    fit: pw.BoxFit.cover,
                  ),
                ),
                pw.SizedBox(width: 16),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      d.name,
                      style: pw.TextStyle(
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        color: _text,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      d.passportNumber,
                      style: const pw.TextStyle(fontSize: 12, color: _gray),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        color: statusColor,
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Text(
                        d.status.label,
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      d.summaryLine,
                      style: const pw.TextStyle(fontSize: 11, color: _text),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              // QR с номером бирки — по нему животное можно найти сканером
              pw.Column(
                children: [
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: d.shortTag,
                    width: 76,
                    height: 76,
                    color: _text,
                    drawText: false,
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    d.shortTag,
                    style: const pw.TextStyle(fontSize: 8, color: _gray),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 20),

          // ── Паспорт ──
          _section('Паспорт'),
          _infoTable([
            ('Вид', d.speciesLabel),
            ('Пол', d.sex?.label ?? '—'),
            ('Порода', _orDash(d.breed)),
            ('Возраст', d.ageText),
            ('Хозяйство', _orDash(d.farmName)),
            ('Регион', _orDash(d.region)),
            ('Номер бирки', d.shortTag),
            ('ИНЖ', _orDash(d.inj)),
            (
              'Последний вес',
              d.lastWeightKg == null ? '—' : _kg(d.lastWeightKg!),
            ),
          ]),
          pw.SizedBox(height: 18),

          // ── Вакцинации ──
          _section('Вакцинации'),
          if (d.vaccinations.isEmpty)
            _empty('Вакцинаций нет')
          else
            _table(
              headers: const [
                'Вакцина',
                'План',
                'Проведена',
                'Статус',
                'Ветеринар',
              ],
              widths: const [3.2, 1.6, 1.6, 1.8, 2.4],
              rows: [
                for (final v in d.vaccinations)
                  [
                    v.name,
                    _date(v.plannedAt),
                    _date(v.doneAt),
                    switch (v.state) {
                      VaccinationState.done => 'Проведена',
                      VaccinationState.overdue => 'Просрочена',
                      VaccinationState.pending => 'Ожидает',
                    },
                    _orDash(v.vetName),
                  ],
              ],
            ),
          pw.SizedBox(height: 18),

          // ── Осмотры ──
          _section('Осмотры'),
          if (d.inspections.isEmpty)
            _empty('Осмотров нет')
          else
            _table(
              headers: const ['Дата', 'Осмотр', 'Результат', 'Заметка'],
              widths: const [1.5, 3, 2.4, 3.2],
              rows: [
                for (final i in d.inspections)
                  [_date(i.date), i.title, _orDash(i.result), _orDash(i.note)],
              ],
            ),
          pw.SizedBox(height: 18),

          // ── Взвешивания ──
          _section('Взвешивания'),
          if (weights.isEmpty)
            _empty('Взвешиваний нет')
          else ...[
            _table(
              headers: const ['Дата', 'Вес'],
              widths: const [2, 2],
              rows: [
                for (final w in weights.take(maxWeights))
                  [_date(w.measuredAt), _kg(w.kg)],
              ],
            ),
            if (weights.length > maxWeights)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 6),
                child: pw.Text(
                  'и ещё ${weights.length - maxWeights} более ранних измерений',
                  style: const pw.TextStyle(fontSize: 9, color: _gray),
                ),
              ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 8),
    child: pw.Text(
      title,
      style: pw.TextStyle(
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
        color: _green,
      ),
    ),
  );

  static pw.Widget _empty(String text) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _greenSoft,
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 10, color: _gray)),
  );

  /// «Название — значение» в две колонки.
  static pw.Widget _infoTable(List<(String, String)> rows) {
    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.6),
      ),
      columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(5)},
      children: [
        for (final (label, value) in rows)
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 6),
                child: pw.Text(
                  label,
                  style: const pw.TextStyle(fontSize: 10, color: _gray),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 6),
                child: pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: _text,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// Таблица с зелёной шапкой.
  static pw.Widget _table({
    required List<String> headers,
    required List<double> widths,
    required List<List<String>> rows,
  }) {
    pw.Widget cell(String text, {bool head = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        style: head
            ? pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _green,
              )
            : const pw.TextStyle(fontSize: 9.5, color: _text),
      ),
    );

    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.6),
      ),
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FlexColumnWidth(widths[i]),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _greenSoft),
          children: [for (final h in headers) cell(h, head: true)],
        ),
        for (final r in rows)
          pw.TableRow(children: [for (final c in r) cell(c)]),
      ],
    );
  }
}
