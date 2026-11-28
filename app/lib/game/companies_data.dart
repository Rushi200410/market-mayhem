import 'dart:math';

import 'package:mm_engine/mm_engine.dart';

/// Fictional companies: name and starting price in rupees.
/// Names, logos and prices will become configurable later.
const List<(String, int)> _seeds = <(String, int)>[
  ('Titanix Technologies', 120),
  ('Nova Energy', 90),
  ('Apex Motors', 150),
  ('BluePeak Finance', 200),
  ('GreenCore Industries', 80),
  ('SkyLink Communications', 110),
  ('Aurora Pharma', 250),
  ('Zenith Steel', 70),
  ('Orbit Aerospace', 300),
  ('Pinnacle Foods', 60),
  ('Quantum Retail', 130),
  ('Helix Biotech', 180),
  ('Ember Oil & Gas', 140),
  ('Coral Shipping', 95),
  ('Vertex Software', 220),
  ('Lumen Power', 75),
  ('Atlas Logistics', 105),
  ('Mosaic Media', 85),
  ('Falcon Airlines', 160),
  ('Nimbus Cloud', 270),
];

const int minCompanies = 6;
int get maxCompanies => _seeds.length;

/// Builds the first [count] companies (ids co1, co2, ...). Each has 1,000
/// shares, a minimum of 10% and a maximum of 500% of its starting price.
List<Company> buildCompanies(int count) {
  final int n = count.clamp(1, _seeds.length);
  return <Company>[
    for (int i = 0; i < n; i++)
      Company(
        id: 'co${i + 1}',
        name: _seeds[i].$1,
        initialPrice: Money.rupees(_seeds[i].$2),
        minPrice: Money.rupees(max(5, _seeds[i].$2 ~/ 10)),
        maxPrice: Money.rupees(_seeds[i].$2 * 5),
        totalShares: 1000,
      ),
  ];
}
