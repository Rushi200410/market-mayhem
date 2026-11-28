import 'game_state.dart';
import 'player.dart';

/// The Chairman of a company, or null if nobody qualifies.
///
/// Chairman status is derived from current holdings every time it is asked,
/// so it is always "recalculated" after any share change. A player qualifies
/// with at least [GameConfig.chairmanMinPercent] of the total shares. That
/// value must be above 50, so two players can never qualify together.
String? chairmanOf(GameState state, String companyId) {
  final company = state.findCompany(companyId);
  if (company == null) return null;

  for (final Player p in state.players) {
    if (!p.isActive) continue;
    final bool qualifies = p.sharesOf(companyId) * 100 >=
        company.totalShares * state.config.chairmanMinPercent;
    if (qualifies) return p.id;
  }
  return null;
}

/// Company id -> Chairman player id (null when there is none).
Map<String, String?> allChairmen(GameState state) => <String, String?>{
      for (final company in state.companies)
        company.id: chairmanOf(state, company.id),
    };
