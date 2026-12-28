import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
export '../constants/app_colors.dart';

const teal = AppColors.primary,
    ink = AppColors.textPrimary,
    muted = AppColors.textSecondary,
    mint = AppColors.mint,
    soft = AppColors.soft,
    line = AppColors.line,
    amber = AppColors.warning,
    rose = AppColors.pending;
const tones = [teal, Color(0xff465ea6), amber, AppColors.accent],
    washes = [soft, Color(0xffe7efff), Color(0xffffefd7), Color(0xfff0ebff)];
const gap = SizedBox(height: 16), gutter = EdgeInsets.fromLTRB(20, 12, 20, 28);
TextStyle face(double size,
        {Color color = ink, FontWeight weight = FontWeight.w600}) =>
    TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.24,
        letterSpacing: size >= 24
            ? -.75
            : size >= 17
                ? -.3
                : 0);
TextStyle note([double size = 13, Color color = muted]) =>
    face(size, color: color, weight: FontWeight.w400);

class FaceTile extends StatelessWidget {
  final String name;
  final double size;
  final bool owner;
  const FaceTile(this.name, {super.key, this.size = 44, this.owner = false});
  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = name.trim().isEmpty
        ? '?'
        : [words.first, if (words.length > 1) words.last]
            .map((w) => w.characters.first.toUpperCase())
            .join();
    final i = name.runes.fold(0, (a, b) => a + b) % 4;
    return CircleAvatar(
        radius: size / 2,
        backgroundColor: owner ? AppColors.deep : washes[i],
        child: Text(initials,
            style: face(size * .35, color: owner ? mint : tones[i])));
  }
}

class Glyph extends StatelessWidget {
  final IconData icon;
  final int tone;
  final double size;
  const Glyph(this.icon, {super.key, this.tone = 0, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: washes[tone], borderRadius: BorderRadius.circular(size * .32)),
      child: Icon(icon, size: size * .51, color: tones[tone]));
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const Panel(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.onTap});
  @override
  Widget build(BuildContext context) => Card(
      child: InkWell(
          onTap: onTap, child: Padding(padding: padding, child: child)));
}

class Section extends StatelessWidget {
  final String title;
  final Widget? action;
  const Section(this.title, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Text(title, style: face(19, weight: FontWeight.w700)),
            if (action != null) action!
          ]));
}

class Flag extends StatelessWidget {
  final String label;
  final Color color;
  const Flag(this.label, {super.key, this.color = teal});
  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(label, style: face(12, color: color)));
}

class PageIntro extends StatelessWidget {
  final String title, caption;
  final Widget? trailing;
  const PageIntro(this.title, this.caption, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20),
      child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: face(29, weight: FontWeight.w700)),
              if (caption.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(caption, style: note(14))
              ]
            ]),
            if (trailing != null) trailing!
          ]));
}

class EmptyPanel extends StatelessWidget {
  final String title, caption;
  final IconData icon;
  const EmptyPanel(this.icon, this.title, this.caption, {super.key});
  @override
  Widget build(BuildContext context) => Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Glyph(icon, size: 52)),
            gap,
            Text(title, style: face(17), textAlign: TextAlign.center),
            const SizedBox(height: 5),
            Text(caption, style: note(14), textAlign: TextAlign.center)
          ]));
}

class FlowRow extends StatelessWidget {
  final Widget leading;
  final String title, subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const FlowRow(
      {super.key,
      required this.leading,
      required this.title,
      required this.subtitle,
      this.trailing,
      this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: face(16),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: note(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis)
                  ]
                ])),
            const SizedBox(width: 6),
            if (trailing != null)
              ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .32),
                  child: trailing!)
            else if (onTap != null)
              const Icon(Icons.chevron_right_rounded, color: muted, size: 21)
          ])));
}

class FlowGroup extends StatelessWidget {
  final List<Widget> children;
  const FlowGroup(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Panel(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (int i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(indent: 16, endIndent: 16),
          children[i]
        ]
      ]));
}

// A crane and stepped skyline in a fixed illustration coordinate system.
class SiteArt extends CustomPainter {
  const SiteArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 180, size.height / 118);
    void box(double x, double y, double w, double h, Color c) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = c);
    final pen = Paint()
      ..color = const Color(0xff76cfb2)
      ..strokeWidth = 1.4;
    void beam(double x, double y, double u, double v) =>
        canvas.drawLine(Offset(x, y), Offset(u, v), pen);
    canvas.drawCircle(const Offset(134, 60), 35, Paint()..color = mint);
    for (final b in [
      (12.0, 99.0, 26.0),
      (38.0, 87.0, 22.0),
      (60.0, 69.0, 22.0),
      (82.0, 82.0, 22.0),
      (104.0, 90.0, 23.0),
      (127.0, 72.0, 18.0),
      (145.0, 65.0, 15.0),
      (160.0, 79.0, 20.0)
    ]) {
      box(b.$1, b.$2, b.$3, 118 - b.$2, const Color(0xff348f7c));
    }
    for (double x = 28; x < 156; x += 8) {
      beam(x, 32, x + 4, 26);
      beam(x + 4, 26, x + 8, 32);
    }
    beam(27, 26, 156, 26);
    beam(27, 32, 156, 32);
    beam(60, 26, 115, 7);
    beam(115, 7, 152, 26);
    beam(111, 26, 115, 7);
    beam(119, 26, 115, 7);
    beam(111, 32, 111, 105);
    beam(119, 32, 119, 105);
    for (double y = 32; y < 98; y += 8) {
      beam(111, y, 119, y + 8);
      beam(119, y, 111, y + 8);
    }
    box(140, 32, 16, 9, teal);
    box(100, 32, 11, 12, mint);
    beam(43, 32, 43, 64);
    box(41, 63, 4, 5, mint);
    for (final b in [
      (1.0, 111.0, 35.0),
      (36.0, 103.0, 28.0),
      (64.0, 85.0, 29.0),
      (93.0, 100.0, 31.0),
      (124.0, 90.0, 24.0),
      (148.0, 76.0, 32.0)
    ]) {
      box(b.$1, b.$2, b.$3, 118 - b.$2, const Color(0xff0b534a));
      for (double x = b.$1 + 5; x < b.$1 + b.$3 - 3; x += 7) {
        for (double y = b.$2 + 5; y < 115; y += 8) {
          box(x, y, 3, 4, const Color(0xff469d85));
        }
      }
    }
  }

  @override
  bool shouldRepaint(SiteArt oldDelegate) => false;
}

class SummaryCard extends StatelessWidget {
  final String title, value, leftLabel, leftValue, rightLabel, rightValue;
  const SummaryCard(
      {super.key,
      required this.title,
      required this.value,
      required this.leftLabel,
      required this.leftValue,
      required this.rightLabel,
      required this.rightValue});
  Widget metric(String label, String amount, IconData icon) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: mint),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: note(13, const Color(0xffd2ebe3))))
        ]),
        const SizedBox(height: 5),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(amount, style: face(20, color: Colors.white)))
      ]));
  @override
  Widget build(BuildContext context) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
                color: Color(0x16003831), offset: Offset(0, 7), blurRadius: 14)
          ],
          gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.topRight,
              colors: [Color(0xff063d37), Color(0xff006456)])),
      child: Column(children: [
        Stack(children: [
          const Positioned.fill(
              child: Align(
                  alignment: Alignment.bottomRight,
                  child: FractionallySizedBox(
                      widthFactor: .51,
                      heightFactor: .94,
                      child: CustomPaint(painter: SiteArt())))),
          Container(
              alignment: Alignment.centerLeft,
              constraints: const BoxConstraints(minHeight: 120),
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 20),
              child: FractionallySizedBox(
                  widthFactor: .55,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: face(14,
                                color: const Color(0xffd4efe6),
                                weight: FontWeight.w500)),
                        const SizedBox(height: 7),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(value,
                                style: face(38,
                                    color: Colors.white,
                                    weight: FontWeight.w700)))
                      ])))
        ]),
        Container(
            color: const Color(0x35002a24),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(children: [
              metric(leftLabel, leftValue, Icons.south_west_rounded),
              Container(
                  width: 1,
                  height: 38,
                  color: Colors.white24,
                  margin: const EdgeInsets.only(left: 8, right: 18)),
              metric(rightLabel, rightValue, Icons.north_east_rounded)
            ]))
      ]));
}
