import 'package:flutter/material.dart';
import '../models.dart';
import '../services/tournament_stats_service.dart';
import '../theme/app_theme.dart';
import '../tournament_models.dart';
import 'tap_scale.dart';

/// Shared responsive tournament leaderboard used in both [TournamentHomeScreen]
/// and [WatchLiveScreen]. Displays category/team filters, Top-3 podium cards,
/// full tabular rankings, and a per-player match-by-match drill-down sheet.
class TournamentStatsView extends StatefulWidget {
  final List<TournamentMatch> playedMatches;

  const TournamentStatsView({
    super.key,
    required this.playedMatches,
  });

  @override
  State<TournamentStatsView> createState() => _TournamentStatsViewState();
}

class _TournamentStatsViewState extends State<TournamentStatsView> {
  static const _battingCats = [
    StatCategory.mostRuns,
    StatCategory.highestScore,
    StatCategory.bestStrikeRate,
    StatCategory.mostFours,
    StatCategory.mostSixes,
    StatCategory.mostHundreds,
    StatCategory.mostFifties,
  ];

  static const _bowlingCats = [
    StatCategory.mostWickets,
    StatCategory.bestEconomy,
    StatCategory.bestBowling,
    StatCategory.mostThreeFourHauls,
    StatCategory.mostFiveWickets,
    StatCategory.mostMaidens,
  ];

  String _group = 'Batting'; // 'Batting' | 'Bowling' | 'Overall'
  StatCategory _category = StatCategory.mostRuns;
  String? _teamFilter;
  bool _showAll = false;

  void _selectGroup(String group) {
    if (_group == group) return;
    setState(() {
      _group = group;
      _showAll = false;
      _category = switch (group) {
        'Bowling' => StatCategory.mostWickets,
        'Overall' => StatCategory.mvp,
        _ => StatCategory.mostRuns,
      };
    });
  }

  void _selectCategory(StatCategory cat) {
    setState(() {
      _category = cat;
      _group = cat.group;
      _showAll = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    final all = TournamentStatsService.aggregate(widget.playedMatches);

    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.leaderboard_outlined,
                  size: 42, color: cs.onSurface.withValues(alpha: 0.28)),
              const SizedBox(height: 10),
              Text(
                'Play some matches to\nsee stats here',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.54),
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final teams = all.map((p) => p.team).toSet().toList()..sort();
    final activeTeam =
        (_teamFilter != null && teams.contains(_teamFilter)) ? _teamFilter : null;
    final scoped = activeTeam == null
        ? all
        : all.where((p) => p.team == activeTeam).toList();

    final ranked = TournamentStatsService.leaderboard(scoped, _category);
    final spec = _tableSpecFor(_category);

    final visibleCount =
        (_showAll || ranked.length <= 10) ? ranked.length : 10;
    final podium = ranked.take(3).toList();
    final rest = visibleCount > 3
        ? ranked.sublist(3, visibleCount)
        : <PlayerStatAggregate>[];

    final subCats = _group == 'Batting'
        ? _battingCats
        : _group == 'Bowling'
            ? _bowlingCats
            : const <StatCategory>[];

    return Column(
      children: [
        // ── Group selector (Batting / Bowling / MVP) ────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(
            children: [
              for (final g in const ['Batting', 'Bowling', 'Overall'])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: g == 'Overall' ? 0 : 6),
                    child: TapScale(
                      onTap: () => _selectGroup(g),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _group == g ? cp.accent : cs.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _group == g ? cp.accent : cp.cardBorder,
                          ),
                        ),
                        child: Text(
                          g == 'Overall' ? 'MVP' : g,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _group == g
                                ? (ThemeData.estimateBrightnessForColor(
                                            cp.accent) ==
                                        Brightness.dark
                                    ? Colors.white
                                    : Colors.black)
                                : cs.onSurface.withValues(alpha: 0.72),
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // ── Sub-category chips ──────────────────────────────────────────────
        if (subCats.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              itemCount: subCats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final cat = subCats[i];
                final sel = cat == _category;
                return TapScale(
                  onTap: () => _selectCategory(cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: sel ? cp.accentSoft : cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: sel ? cp.accent : cp.cardBorder,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        cat.label,
                        style: TextStyle(
                          color: sel
                              ? cp.accent
                              : cs.onSurface.withValues(alpha: 0.68),
                          fontSize: 11.5,
                          fontWeight:
                              sel ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

        // ── Team filter chips ───────────────────────────────────────────────
        if (teams.length > 1)
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
              children: [
                _teamFilterChip(
                  label: 'All Teams',
                  selected: activeTeam == null,
                  onTap: () => setState(() {
                    _teamFilter = null;
                    _showAll = false;
                  }),
                ),
                for (final t in teams) ...[
                  const SizedBox(width: 6),
                  _teamFilterChip(
                    label: t,
                    selected: activeTeam == t,
                    onTap: () => setState(() {
                      _teamFilter = activeTeam == t ? null : t;
                      _showAll = false;
                    }),
                  ),
                ],
              ],
            ),
          ),

        const SizedBox(height: 6),

        // ── Leaderboard body ────────────────────────────────────────────────
        Expanded(
          child: ranked.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _emptyHintFor(_category),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.54),
                        fontSize: 13,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                  children: [
                    // Podium Top 1–3
                    if (podium.isNotEmpty) ...[
                      _podiumHeroCard(podium[0], spec),
                      if (podium.length > 1) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _podiumMiniCard(
                                podium[1],
                                2,
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569),
                                spec,
                              ),
                            ),
                            if (podium.length > 2) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: _podiumMiniCard(
                                  podium[2],
                                  3,
                                  const Color(0xFFD97706),
                                  spec,
                                ),
                              ),
                            ] else
                              const Spacer(),
                          ],
                        ),
                      ],
                    ],

                    // Remaining table (#4+)
                    if (rest.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cp.cardBorder),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding:
                                  const EdgeInsets.fromLTRB(10, 8, 10, 8),
                              decoration: BoxDecoration(
                                color: cp.tableHeader,
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(11)),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 24,
                                    child: Text(
                                      '#',
                                      style: TextStyle(
                                        color:
                                            cs.onSurface.withValues(alpha: 0.45),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      'PLAYER',
                                      style: TextStyle(
                                        color:
                                            cs.onSurface.withValues(alpha: 0.45),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  for (int ci = 0; ci < spec.headers.length; ci++)
                                    SizedBox(
                                      width: spec.widths[ci],
                                      child: Text(
                                        spec.headers[ci],
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          color: ci == spec.primaryIndex
                                              ? cp.accent
                                              : cs.onSurface
                                                  .withValues(alpha: 0.45),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            for (int i = 0; i < rest.length; i++) ...[
                              _tableRow(rest[i], i + 4, i, spec),
                              if (i < rest.length - 1)
                                Divider(height: 1, color: cs.outlineVariant),
                            ],
                          ],
                        ),
                      ),
                    ],

                    if (ranked.length > 10) ...[
                      const SizedBox(height: 10),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _showAll = !_showAll),
                          icon: Icon(
                            _showAll ? Icons.expand_less : Icons.expand_more,
                            size: 16,
                          ),
                          label: Text(
                            _showAll
                                ? 'Show top 10'
                                : 'Show all ${ranked.length} players',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _teamFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = context.cs;
    final cp = context.cp;
    return TapScale(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? cp.goldSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? cp.gold.withValues(alpha: 0.7) : cp.cardBorder,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? cp.gold
                  : cs.onSurface.withValues(alpha: 0.6),
              fontSize: 11,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _podiumHeroCard(PlayerStatAggregate p, _StatTableSpec spec) {
    final cs = context.cs;
    final cp = context.cp;
    final vals = spec.values(p);
    final primVal = vals[spec.primaryIndex];
    final primHeader = spec.headers[spec.primaryIndex];
    final secondary = <String>[
      for (int i = 0; i < vals.length; i++)
        if (i != spec.primaryIndex) '${spec.headers[i]} ${vals[i]}',
    ].join('  ·  ');

    return TapScale(
      haptic: true,
      onTap: () => _showPlayerDetail(p),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              cp.gold.withValues(alpha: 0.14),
              cs.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cp.gold.withValues(alpha: 0.55), width: 1.4),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: cp.goldSoft,
                shape: BoxShape.circle,
                border: Border.all(color: cp.gold),
              ),
              child: Center(
                child: Text(
                  '1',
                  style: TextStyle(
                    color: cp.gold,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        p.team,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.5),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    secondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.62),
                      fontSize: 11,
                      fontFeatures: kTabularNumbers,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  primVal,
                  style: TextStyle(
                    color: cp.gold,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  primHeader,
                  style: TextStyle(
                    color: cp.gold.withValues(alpha: 0.8),
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _podiumMiniCard(
    PlayerStatAggregate p,
    int rank,
    Color medalColor,
    _StatTableSpec spec,
  ) {
    final cs = context.cs;
    final cp = context.cp;
    final vals = spec.values(p);
    final primVal = vals[spec.primaryIndex];
    final primHeader = spec.headers[spec.primaryIndex];
    return TapScale(
      haptic: true,
      onTap: () => _showPlayerDetail(p),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cp.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: medalColor.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(color: medalColor.withValues(alpha: 0.7)),
              ),
              child: Center(
                child: Text(
                  '$rank',
                  style: TextStyle(
                    color: medalColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    p.team,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.45),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  primVal,
                  style: TextStyle(
                    color: cp.accent,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
                Text(
                  primHeader,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.42),
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tableRow(
    PlayerStatAggregate p,
    int rank,
    int altIndex,
    _StatTableSpec spec,
  ) {
    final cs = context.cs;
    final cp = context.cp;
    final vals = spec.values(p);
    return InkWell(
      onTap: () => _showPlayerDetail(p),
      child: Container(
        color: altIndex.isEven ? Colors.transparent : cp.tableRowAlt,
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '$rank',
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.45),
                  fontSize: 11,
                  fontFeatures: kTabularNumbers,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    p.team,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.44),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            for (int ci = 0; ci < vals.length; ci++)
              SizedBox(
                width: spec.widths[ci],
                child: Text(
                  vals[ci],
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: ci == spec.primaryIndex
                        ? cp.accent
                        : cs.onSurface.withValues(alpha: 0.78),
                    fontSize: 12,
                    fontWeight: ci == spec.primaryIndex
                        ? FontWeight.bold
                        : FontWeight.normal,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _emptyHintFor(StatCategory cat) => switch (cat) {
        StatCategory.bestStrikeRate =>
          'Requires min. ${TournamentStatsService.minBallsForSR} balls faced',
        StatCategory.bestEconomy =>
          'Requires min. ${TournamentStatsService.minOversForEcon.toInt()} overs bowled',
        _ => 'No data yet for ${cat.label}',
      };

  _StatTableSpec _tableSpecFor(StatCategory cat) => switch (cat) {
        StatCategory.mostRuns => _StatTableSpec(
            headers: const ['M', 'RUNS', 'AVG', 'SR'],
            widths: const [28, 42, 44, 44],
            primaryIndex: 1,
            values: (p) => [
              '${p.matches}',
              '${p.totalRuns}',
              p.battingAvgDisplay,
              p.strikeRate.toStringAsFixed(1),
            ],
          ),
        StatCategory.highestScore => _StatTableSpec(
            headers: const ['HS', 'RUNS', 'AVG'],
            widths: const [44, 44, 44],
            primaryIndex: 0,
            values: (p) => [
              p.highScoreDisplay,
              '${p.totalRuns}',
              p.battingAvgDisplay,
            ],
          ),
        StatCategory.bestStrikeRate => _StatTableSpec(
            headers: const ['INN', 'RUNS', 'B', 'SR'],
            widths: const [32, 42, 36, 48],
            primaryIndex: 3,
            values: (p) => [
              '${p.innings}',
              '${p.totalRuns}',
              '${p.totalBalls}',
              p.strikeRate.toStringAsFixed(1),
            ],
          ),
        StatCategory.mostFours => _StatTableSpec(
            headers: const ['M', 'INN', '4s', 'RUNS'],
            widths: const [28, 32, 36, 44],
            primaryIndex: 2,
            values: (p) =>
                ['${p.matches}', '${p.innings}', '${p.fours}', '${p.totalRuns}'],
          ),
        StatCategory.mostSixes => _StatTableSpec(
            headers: const ['M', 'INN', '6s', 'RUNS'],
            widths: const [28, 32, 36, 44],
            primaryIndex: 2,
            values: (p) =>
                ['${p.matches}', '${p.innings}', '${p.sixes}', '${p.totalRuns}'],
          ),
        StatCategory.mostHundreds => _StatTableSpec(
            headers: const ['M', '100s', '50s', 'RUNS'],
            widths: const [28, 38, 34, 44],
            primaryIndex: 1,
            values: (p) => [
              '${p.matches}',
              '${p.hundreds}',
              '${p.fifties}',
              '${p.totalRuns}',
            ],
          ),
        StatCategory.mostFifties => _StatTableSpec(
            headers: const ['M', '50s', '100s', 'RUNS'],
            widths: const [28, 36, 38, 44],
            primaryIndex: 1,
            values: (p) => [
              '${p.matches}',
              '${p.fifties}',
              '${p.hundreds}',
              '${p.totalRuns}',
            ],
          ),
        StatCategory.mostWickets => _StatTableSpec(
            headers: const ['M', 'WKTS', 'AVG', 'ECO'],
            widths: const [28, 40, 42, 42],
            primaryIndex: 1,
            values: (p) => [
              '${p.matches}',
              '${p.wickets}',
              p.bowlingAvgDisplay,
              p.economy.toStringAsFixed(2),
            ],
          ),
        StatCategory.bestEconomy => _StatTableSpec(
            headers: const ['OV', 'R', 'WKTS', 'ECO'],
            widths: const [38, 36, 38, 44],
            primaryIndex: 3,
            values: (p) => [
              p.oversDisplay,
              '${p.runsConceded}',
              '${p.wickets}',
              p.economy.toStringAsFixed(2),
            ],
          ),
        StatCategory.bestBowling => _StatTableSpec(
            headers: const ['BBI', 'WKTS', 'ECO'],
            widths: const [46, 40, 42],
            primaryIndex: 0,
            values: (p) => [
              p.bestBowlingDisplay,
              '${p.wickets}',
              p.economy.toStringAsFixed(2),
            ],
          ),
        StatCategory.mostThreeFourHauls => _StatTableSpec(
            headers: const ['M', '3W', '4W', 'HAULS'],
            widths: const [28, 34, 34, 48],
            primaryIndex: 3,
            values: (p) => [
              '${p.matches}',
              '${p.threeWickets}',
              '${p.fourWickets}',
              '${p.threeFourWickets}',
            ],
          ),
        StatCategory.mostFiveWickets => _StatTableSpec(
            headers: const ['M', '5W', 'WKTS', 'ECO'],
            widths: const [28, 32, 40, 42],
            primaryIndex: 1,
            values: (p) => [
              '${p.matches}',
              '${p.fiveWickets}',
              '${p.wickets}',
              p.economy.toStringAsFixed(2),
            ],
          ),
        StatCategory.mostMaidens => _StatTableSpec(
            headers: const ['OV', 'MDN', 'WKTS', 'ECO'],
            widths: const [38, 36, 38, 42],
            primaryIndex: 1,
            values: (p) => [
              p.oversDisplay,
              '${p.maidens}',
              '${p.wickets}',
              p.economy.toStringAsFixed(2),
            ],
          ),
        StatCategory.mvp => _StatTableSpec(
            headers: const ['M', 'RUNS', 'WKTS', 'PTS'],
            widths: const [28, 42, 40, 46],
            primaryIndex: 3,
            values: (p) => [
              '${p.matches}',
              '${p.totalRuns}',
              '${p.wickets}',
              p.impactPoints.round().toString(),
            ],
          ),
      };

  // ── Player detail bottom sheet ────────────────────────────────────────────

  void _showPlayerDetail(PlayerStatAggregate p) {
    final cs = context.cs;
    final cp = context.cp;
    final roleLabel = switch (p.role) {
      PlayerRole.batter => p.isWicketKeeper ? 'Batter (WK)' : 'Batter',
      PlayerRole.bowler => 'Bowler',
      PlayerRole.allRounder =>
        p.isWicketKeeper ? 'All-Rounder (WK)' : 'All-Rounder',
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.68,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${p.team}  ·  $roleLabel  ·  ${p.matches} Match${p.matches == 1 ? '' : 'es'}',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: cp.goldSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cp.gold.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        p.impactPoints.round().toString(),
                        style: TextStyle(
                          color: cp.gold,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          fontFeatures: kTabularNumbers,
                        ),
                      ),
                      Text(
                        'MVP PTS',
                        style: TextStyle(
                          color: cp.gold,
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (p.innings > 0) ...[
              const SizedBox(height: 16),
              _detailSectionTitle('BATTING', cp.accent),
              const SizedBox(height: 6),
              _statGrid([
                ('Inn', '${p.innings}'),
                ('NO', '${p.notOuts}'),
                ('Runs', '${p.totalRuns}'),
                ('HS', p.highScoreDisplay),
                ('Avg', p.battingAvgDisplay),
                ('SR', p.strikeRate.toStringAsFixed(1)),
                ('4s / 6s', '${p.fours}/${p.sixes}'),
                ('50 / 100', '${p.fifties}/${p.hundreds}'),
              ]),
            ],
            if (p.ballsBowled > 0) ...[
              const SizedBox(height: 16),
              _detailSectionTitle('BOWLING', cp.wicket),
              const SizedBox(height: 6),
              _statGrid([
                ('Overs', p.oversDisplay),
                ('Mdn', '${p.maidens}'),
                ('Runs', '${p.runsConceded}'),
                ('Wkts', '${p.wickets}'),
                ('BBI', p.bestBowlingDisplay),
                ('Avg', p.bowlingAvgDisplay),
                ('Econ', p.economy.toStringAsFixed(2)),
                ('3W/4W/5W', '${p.threeWickets}/${p.fourWickets}/${p.fiveWickets}'),
              ]),
            ],
            if (p.matchLogs.isNotEmpty) ...[
              const SizedBox(height: 18),
              _detailSectionTitle('MATCH LOGS', cp.gold),
              const SizedBox(height: 6),
              for (final log in p.matchLogs)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cp.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'vs ${log.opponent}',
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Text(
                            '${log.phase} · ${log.formatLabel}',
                            style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.45),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final b in log.battingLines)
                            _logPill('BAT $b', cp.accent),
                          for (final bw in log.bowlingLines)
                            _logPill('BOWL $bw', cp.wicket),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailSectionTitle(String label, Color color) => Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.4,
        ),
      );

  Widget _statGrid(List<(String, String)> cells) {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 10,
        children: cells.map((c) {
          return SizedBox(
            width: 74,
            child: Column(
              children: [
                Text(
                  c.$2,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  c.$1,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.48),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _logPill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFeatures: kTabularNumbers,
          ),
        ),
      );
}

class _StatTableSpec {
  final List<String> headers;
  final List<double> widths;
  final int primaryIndex;
  final List<String> Function(PlayerStatAggregate) values;

  const _StatTableSpec({
    required this.headers,
    required this.widths,
    required this.primaryIndex,
    required this.values,
  });
}
