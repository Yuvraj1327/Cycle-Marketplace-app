import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/common.dart';

const _gold = Color(0xFFF2A91E);

/// Read-only stars for [value] (0-5, halves shown).
class StarRating extends StatelessWidget {
  const StarRating(this.value, {super.key, this.size = 18});
  final double value;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${value.toStringAsFixed(1)} out of 5 stars',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            value >= i - .25
                ? Icons.star_rounded
                : (value >= i - .75
                      ? Icons.star_half_rounded
                      : Icons.star_outline_rounded),
            size: size,
            color: value >= i - .75 ? _gold : context.palette.line,
          ),
      ],
    ),
  );
}

/// Tappable 1-5 stars.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;
  static const labels = ['Poor', 'Fair', 'Good', 'Very good', 'Excellent'];
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          for (var i = 1; i <= 5; i++)
            Semantics(
              button: true,
              label: '$i star${i == 1 ? '' : 's'}',
              selected: value == i,
              child: InkResponse(
                radius: 26,
                onTap: () => onChanged(i),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    value >= i
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 40,
                    color: value >= i ? _gold : context.palette.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
      if (value > 0)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            labels[value - 1],
            style: TextStyle(
              color: context.palette.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
    ],
  );
}

/// Opens a photo full screen (pinch to zoom).
void showPhoto(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (_) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: Center(
                child: AppNetworkImage(url, fit: BoxFit.contain, radius: 0),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: 'Close',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
