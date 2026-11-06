import 'package:flutter/material.dart';

abstract class AppColors {
  // ───────── Green ramp ─────────
  static const green50 = Color(0xFFF0F6EE); // тихая фоновая подложка
  static const green100 = Color(0xFFE6F0E5); // слабое выделение
  static const green200 = Color(
    0xFFC8DEC8,
  ); // акцентная граница (в макете опечатка "#hbv", значение подобрано на глаз)
  static const green300 = Color(0xFF9AC398); // иллюстрации и графики
  static const green400 = Color(0xFF6AA571); // не для мелкого текста
  static const green500 = Color(0xFF448958); // графики и вторичный акцент
  static const green600 = Color(0xFF246B45); // primary, основные действия
  static const green700 = Color(0xFF1C5436); // pressed, нажатие
  static const green800 = Color(0xFF163E2A); // тёмная карточка / бренд
  static const green900 = Color(0xFF102C1E); // самая глубокая подложка

  // ───────── Neutral ─────────
  static const neutral0 = Color(0xFFFFFFFF); // surface, карточки
  static const neutral50 = Color(0xFFF5F7F1); // canvas, фон приложения
  static const neutral100 = Color(0xFFEEF1EB); // disabled, подложка
  static const neutral200 = Color(0xFFE1E7DD); // border, разделители
  static const neutral400 = Color(0xFFA4AEA3); // нейтральные графики
  static const neutral500 = Color(0xFF768177); // legacy secondary
  static const neutral600 = Color(0xFF5E6D62); // secondary, вторичный текст
  static const neutral900 = Color(0xFF202F26); // ink, основной текст

  // ───────── Semantic ─────────
  static const successText = Color(0xFF246B45); // в порядке / завершено
  static const successBg = Color(0xFFE6F0E5); // успех / подложка
  static const warningText = Color(0xFF865718); // доступное исходного #9B681E
  static const warningBg = Color(0xFFFAEFD9); // внимание / осмотр
  static const errorText = Color(
    0xFFA63F36,
  ); // ошибка / разрушительное действие
  static const errorBg = Color(0xFFFBECE8); // ошибка / подложка
  static const infoText = Color(0xFF315D83); // информация без тревоги
  static const infoBg = Color(0xFFEAF1F8); // информация / подложка

  // ───────── Роли (то, что используется в виджетах) ─────────
  static const primary = green600;
  static const primaryPressed = green700;
  static const bg = neutral50;
  static const surface = neutral0;
  static const divider = neutral200;
  static const disabled = neutral100;

  // Старые имена оставлены, чтобы остальные файлы не ломались
  static const ink = neutral900;
  static const inkSoft = neutral600;
  static const brand = green600;
  static const brandLight = green600;
  static const border = green200; // рамка поля ввода
  static const placeholderBg = neutral100;
  static const placeholderLine = neutral400;
}
