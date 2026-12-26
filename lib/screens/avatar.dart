import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// One sheet of a pixel picture, 16 by 16. Each letter is a colour in
/// [_palette], and a dot is see-through.
typedef PixelLayer = List<String>;

const _palette = {
  'H': AppColors.avatarHair,
  'h': AppColors.avatarHairLight,
  'S': AppColors.avatarSkin,
  's': AppColors.avatarShade,
  'E': AppColors.avatarEyes,
  'J': AppColors.avatarShirt,
  'j': AppColors.avatarShirtLight,
  'B': AppColors.cyan,
};

const PixelLayer _shirt = [
  '', '', '', '', '', '', '', '', '', '', '', '', //
  '....JJ....JJ....',
  '..JJjJJ..JJjJJ..',
  '.JJJJjJJJJjJJJJ.',
  'JJJJJJjjjjJJJJJJ',
];

const PixelLayer _head = [
  '', '', '', '', '', //
  '...SSSSSSSSSS...',
  '...SSSSSSSSSS...',
  '..SSSSSSSSSSSS..',
  '..SSSESSSSESSS..',
  '..sSSESSSSESSs..',
  '...SSSSSSSSSS...',
  '...SSSSssSSSS...',
  '....sSSSSSSs....',
  '......ssss......',
];

const PixelLayer _hair = [
  '.....HHH.HH.....',
  '...HHhhHHHHHH...',
  '..HHhhHHHhHHHH..',
  '..HhhHHHHHhHHH..',
  '.HHHHHHHHHHHHHH.',
  '.HHHHHHHHHHHHHH.',
  '.HHHH.HHH.HH.HH.',
  '.HH..........HH.',
  '.H............H.',
];

const PixelLayer _headband = [
  '', '', '', '', //
  '..BBBBBBBBBBBBB.',
  '..............BB',
  '..............B.',
];

/// The character, from back to front. Items could become more layers later.
const avatarLayers = [_shirt, _head, _hair, _headband];

/// The avatar in a glowing ring.
class AvatarFrame extends StatelessWidget {
  const AvatarFrame({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.playerCard,
          border: Border.all(
            color: AppColors.violet,
            width: size > 80 ? 3 : 2,
          ),
          boxShadow: neonGlow(AppColors.violet),
        ),
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.only(top: size / 10),
        child: const CustomPaint(
          painter: _PixelPainter(avatarLayers),
          child: SizedBox.expand(),
        ),
      );
}

class _PixelPainter extends CustomPainter {
  const _PixelPainter(this.layers);

  final List<PixelLayer> layers;

  static const _across = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final pixel = size.shortestSide / _across;
    canvas.translate((size.width - pixel * _across) / 2, 0);
    final paint = Paint()..isAntiAlias = false;
    for (final layer in layers) {
      for (final (y, row) in layer.indexed) {
        for (var x = 0; x < row.length; x++) {
          final color = _palette[row[x]];
          if (color == null) continue;
          canvas.drawRect(
            Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
            paint..color = color,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PixelPainter old) => old.layers != layers;
}
