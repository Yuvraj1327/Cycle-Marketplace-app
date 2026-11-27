import '../products/models.dart';

/// Bundled artwork for categories. The backend's own `image_url` always wins; these are the fallbacks.
const _icons = 'assets/images/categories';
const _parts = 'assets/images/parts';

/// Icon tile (rounded mint square with a green icon) for a top-level category: matched on the backend's
/// category kind first, then on the name for categories the admin adds later (tools, apparel, deals).
String? categoryIconAsset(Category c) {
  final n = c.name.toLowerCase();
  if (n.contains('tool')) return '$_icons/tools.png';
  if (n.contains('apparel') || n.contains('cloth') || n.contains('jersey')) {
    return '$_icons/apparel.png';
  }
  if (n.contains('deal') || n.contains('offer')) return '$_icons/deals.png';
  return switch (c.kind) {
    'new_cycle' || 'used_cycle' => '$_icons/cycles.png',
    'spare_part' => '$_icons/parts.png',
    'accessory' => '$_icons/accessories.png',
    _ => null,
  };
}

/// Photo for a bike-part sub-category, matched on its name ("Brakes", "Gears & Drivetrain", "Tyres", ...).
String? partImageAsset(String name) {
  final n = name.toLowerCase();
  const rules = <(List<String>, String)>[
    (['brake'], 'brakes'),
    (['gear', 'drivetrain'], 'gears_drivetrain'),
    (['crank'], 'crankset'),
    (['tyre', 'tire'], 'tyres'),
    (['fork', 'suspension'], 'forks'),
    (['pedal'], 'pedals'),
    (['saddle', 'seat'], 'saddle'),
    (['handlebar', 'stem', 'grip'], 'handlebar_stem'),
  ];
  for (final (words, file) in rules) {
    if (words.any(n.contains)) return '$_parts/$file.jpg';
  }
  return null;
}
