// Run flutter test tool/render_icon.dart, then dart run flutter_launcher_icons.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Render Kooli launcher assets', () async {
    final source = await File('assets/images/kooli.svg').readAsString();
    for (final foreground in [false, true]) {
      final picture = await vg.loadPicture(
          SvgStringLoader(foreground
              ? source.replaceFirst(RegExp('<rect[^>]+/>'), '')
              : source),
          null);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      const size = 1024;
      final scale = foreground ? 5.5 : 8.0;
      final inset = (size - 128 * scale) / 2;
      canvas.translate(inset, inset);
      canvas.scale(scale);
      canvas.drawPicture(picture.picture);
      final raster = recorder.endRecording();
      final image = await raster.toImage(size, size);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(foreground ? 'tool/foreground.png' : 'assets/images/logo.png')
          .writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
      raster.dispose();
      picture.picture.dispose();
    }
  });
}
