import 'package:flutter/material.dart';
import '../../core/theme/flow_ui.dart';

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(
                dimension: 40,
                child:
                    Image.asset('assets/images/logo.png', fit: BoxFit.cover))),
        const SizedBox(width: 9),
        Text('Kooli',
            style: face(24, color: Colors.white, weight: FontWeight.w700))
      ]);
}

class AccountLayout extends StatelessWidget {
  final String title, caption;
  final Widget child;
  const AccountLayout(
      {super.key,
      required this.title,
      required this.caption,
      required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
          body: SingleChildScrollView(
              child: Column(children: [
        Container(
            decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [AppColors.deep, teal])),
            child: SafeArea(
                bottom: false,
                child: Stack(children: [
                  const SizedBox(width: double.infinity, height: 172),
                  const Positioned(
                      bottom: 0,
                      right: 0,
                      child: CustomPaint(
                          size: Size(190, 125), painter: SiteArt())),
                  const Positioned(
                      left: 24, top: 32, child: FittedBox(child: Wordmark()))
                ]))),
        SafeArea(
            top: false,
            child: Container(
                constraints: const BoxConstraints(maxWidth: 510),
                padding: const EdgeInsets.all(24),
                child: Column(children: [PageIntro(title, caption), child])))
      ])));
}
