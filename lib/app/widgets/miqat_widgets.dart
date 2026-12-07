import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// بطاقة موحّدة لكل الشاشات (البند 7): نفس نصف القطر (16) والحد
/// والحشوة (16) والظل الخفيف، وألوانها من لوحة التطبيق (الأخضر/الذهبي)
/// فتتبع الوضع الفاتح والليلي تلقائياً.
class MiqatCard extends StatelessWidget {
  const MiqatCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppDesign.cardPadding),
    this.margin,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Container(
      margin: margin,
      decoration: AppDesign.cardDecoration(isDark),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppDesign.cardBorderRadius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return card;
  }
}

/// حالة فارغة موحّدة لكل القوائم (البند 7): أيقونة مناسبة داخل دائرة
/// ذهبية خفيفة + عنوان ودود + وصف قصير + زر واحد يبدأ الفعل.
/// تُستخدم بدل `Center(child: Text('لا توجد ...'))` في كل الشاشات.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;

  /// نص زر الفعل (مثل «ابدأ القراءة» أو «أضف أول إشارة»).
  /// إن كان null لا يظهر زر.
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppDesign.gold(isDark);
    final heading = AndalusianPalette.heading(isDark);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: heading.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 48, color: gold),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: heading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.7,
                color: AndalusianPalette.textSecondary(isDark),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(actionLabel!),
                style: FilledButton.styleFrom(
                  backgroundColor: AndalusianPalette.primaryGreen,
                  foregroundColor: const Color(0xFFECE4D1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppDesign.innerBorderRadius,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
