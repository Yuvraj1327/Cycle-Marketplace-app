import 'package:flutter/material.dart';

/// The Cycle Vendor mark. One widget so every screen shows the same asset.
class VendorLogo extends StatelessWidget {
  const VendorLogo({super.key, this.size = 48});
  final double size;

  static const asset = 'assets/images/brand/vendor_logo.png';

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
    semanticLabel: 'Cycle Vendor logo',
  );
}
