import 'package:flutter/material.dart';
import '../core/app_constants.dart';

class PageFrame extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Future<void> Function()? onRefresh;

  const PageFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(title, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
        const SizedBox(height: 7),
        Text(subtitle, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 22),
        child,
      ],
    );
    return onRefresh != null ? RefreshIndicator(onRefresh: onRefresh!, child: list) : list;
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: kDark));
}

class InfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final Color? trailingColor;

  const InfoTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.trailingColor,
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFEDE7F6),
              child: Icon(icon, color: kPurple, size: 20),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: kDark)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                ],
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: TextStyle(fontWeight: FontWeight.bold, color: trailingColor ?? kPurple),
              ),
          ],
        ),
      );
}
