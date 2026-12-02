import 'dart:math';

import 'package:mm_engine/mm_engine.dart';

/// Which set of companies a new game uses.
enum MarketPreset { india, global }

extension MarketPresetInfo on MarketPreset {
  String get label => switch (this) {
        MarketPreset.india => 'India (NSE / BSE)',
        MarketPreset.global => 'Global / US',
      };
}

/// Company name and a made-up starting price in rupees. The names are real
/// companies used for fun, like in a board game; the prices, cards and events
/// are invented and have nothing to do with the real market.
const List<(String, int)> _indiaSeeds = <(String, int)>[
  ('Reliance', 250),
  ('Tata Motors', 130),
  ('TCS', 300),
  ('ONGC', 70),
  ('Infosys', 160),
  ('HDFC Bank', 190),
  ('Zomato', 110),
  ('ICICI Bank', 150),
  ('SBI', 95),
  ('Wipro', 85),
  ('Bharti Airtel', 140),
  ('Adani Ports', 120),
  ('L&T', 220),
  ('ITC', 75),
  ('Maruti Suzuki', 260),
  ('Asian Paints', 180),
  ('Sun Pharma', 125),
  ('Titan', 200),
  ('Nykaa', 65),
  ('Paytm', 60),
];

const List<(String, int)> _globalSeeds = <(String, int)>[
  ('Apple', 280),
  ('Microsoft', 300),
  ('Amazon', 220),
  ('Tesla', 180),
  ('NVIDIA', 270),
  ('Google', 200),
  ('Meta', 240),
  ('Netflix', 210),
  ('Coca-Cola', 70),
  ('Disney', 110),
  ('Nike', 100),
  ("McDonald's", 150),
  ('Boeing', 130),
  ('Intel', 60),
  ('Walmart', 120),
  ('Visa', 190),
  ('JPMorgan', 170),
  ('Pfizer', 65),
  ('Ford', 75),
  ('Uber', 90),
];

List<(String, int)> _seedsFor(MarketPreset preset) =>
    preset == MarketPreset.india ? _indiaSeeds : _globalSeeds;

const int minCompanies = 6;
int get maxCompanies => _indiaSeeds.length;

/// Builds the first [count] companies (ids co1, co2, ...). Each has 1,000
/// shares, a minimum of 10% and a maximum of 500% of its starting price.
List<Company> buildCompanies(
  int count, {
  MarketPreset preset = MarketPreset.india,
}) {
  final List<(String, int)> seeds = _seedsFor(preset);
  final int n = count.clamp(1, seeds.length);
  return <Company>[
    for (int i = 0; i < n; i++)
      Company(
        id: 'co${i + 1}',
        name: seeds[i].$1,
        initialPrice: Money.rupees(seeds[i].$2),
        minPrice: Money.rupees(max(5, seeds[i].$2 ~/ 10)),
        maxPrice: Money.rupees(seeds[i].$2 * 5),
        totalShares: 1000,
      ),
  ];
}
