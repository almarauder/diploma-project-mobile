import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// ignore_for_file: constant_identifier_names

abstract final class AppIcons {
  static const ai = 'ai_icon';
  static const phone = 'phone';
  static const filter = 'filter';
  static const heart_pulse = 'heart_pulse';
  static const home = 'home_icon';
  static const land_plot = 'land_plot';
  static const livestock = 'livestock_icon';
  static const profile = 'profile_icon';
  static const qr_code = 'qr_code';
  static const stethoscope = 'stethoscope';
  static const vaccine = 'vaccine';
  static const calendar = 'calendar';
  static const droplets = 'droplets';
  static const clipboard = 'clipboard';
  static const security = 'shield';
  static const settings = 'settings';
  static const weight = 'scale';
  static const camera = 'camera';
  static const export = 'export';
  static const edit = 'pencil';
  static const tag = 'tag';
  static const sync = 'sync';
  static const sync_off = 'sync_off';
  static const clipboard_check = 'clipboard_check';
  static const like = 'like';
  static const dislike = 'dislike';
  static const share = 'share';
  static const copy = 'copy';
  static const paperclip = 'paperclip';
  static const dialog = 'dialog';
  static const menu = 'three_lines';
}

class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 24, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color;
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: SvgPicture.asset(
          'assets/images/$name.svg',
          width: size,
          height: size,
          colorFilter: c == null ? null : ColorFilter.mode(c, BlendMode.srcIn),
        ),
      ),
    );
  }
}
