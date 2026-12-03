import 'package:flutter/material.dart';
import '../../core/services/emotion.dart';

// وش آيرس: سحابة بحدود زرقاء، صور ثابتة بتتبدل بتلاشي.
class IrisFace extends StatelessWidget {
  final IrisEmotion emotion;
  final double size;
  const IrisFace({super.key, required this.emotion, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: Image.asset('assets/faces/face_${emotion.name}.png',
            key: ValueKey(emotion),
            width: size,
            height: size,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium),
      ),
    );
  }
}
