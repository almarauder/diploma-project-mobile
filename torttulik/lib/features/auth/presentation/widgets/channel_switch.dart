import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

enum OtpChannel { sms, whatsapp }

/// Переключатель SMS / WhatsApp.
class ChannelSwitch extends StatelessWidget {
  const ChannelSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final OtpChannel value;
  final ValueChanged<OtpChannel> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.green100.withAlpha(150),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.green200, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Segment(
              label: 'SMS',
              icon: Icons.chat_bubble_outline,
              selected: value == OtpChannel.sms,
              onTap: () => onChanged(OtpChannel.sms),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _Segment(
              label: 'WhatsApp',
              icon: Icons.chat_outlined,
              selected: value == OtpChannel.whatsapp,
              onTap: () => onChanged(OtpChannel.whatsapp),
            ),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.green800 : AppColors.neutral600;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 48,
        decoration: BoxDecoration(
          color: selected ? null : AppColors.neutral0,
          gradient: selected
              ? const LinearGradient(
                  colors: [AppColors.green200, AppColors.green400],
                )
              : null,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
