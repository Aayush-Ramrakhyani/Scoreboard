import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import '../theme/app_theme.dart';
import 'mode_select_screen.dart';

/// Read-only scorecard view with tabs for each innings. Shows batting,
/// bowling, fall-of-wicket, partnerships, and an animated over-by-over chart.
class ScorecardScreen extends StatefulWidget {
  final MatchState state;
  final VoidCallback? onBackToTournament;
  const ScorecardScreen({
    super.key,
    required this.state,
    this.onBackToTournament,
  });
  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  List<(Innings, int)> get _inningsList {
    final ms = widget.state;
    final result = <(Innings, int)>[];
    result.add((ms.innings1, 1));
    if (ms.currentInnings >= 2) result.add((ms.innings2, 2));
    if (ms.innings3 != null) result.add((ms.innings3!, 3));
    if (ms.innings4 != null) result.add((ms.innings4!, 4));
    return result;
  }

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: _inningsList.length, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.state;
    final cs = context.cs;
    final cp = context.cp;
    final innings = _inningsList;
    const ordinals = ['1st', '2nd', '3rd', '4th'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scorecard'),
        actions: [
          if (ms.matchOver)
            TextButton.icon(
              onPressed: () {
                if (widget.onBackToTournament != null) {
                  Navigator.pop(context);
                  widget.onBackToTournament!();
                } else {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const ModeSelectScreen()),
                    (_) => false,
                  );
                }
              },
              icon: Icon(
                widget.onBackToTournament != null
                    ? Icons.arrow_back
                    : Icons.home_outlined,
                color: cp.accent,
              ),
              label: Text(
                widget.onBackToTournament != null
                    ? 'Back to Tournament'
                    : 'Home',
                style: TextStyle(color: cp.accent, fontWeight: FontWeight.bold),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: cs.onSurface,
          unselectedLabelColor: cs.onSurface.withValues(alpha: 0.45),
          indicatorColor: cp.accent,
          isScrollable: innings.length > 2,
          tabs: innings.map((e) {
            final n = e.$2;
            final label = ms.setup.isTest
                ? '${ms.battingTeamIn(n)} (${ordinals[n - 1]})'
                : '${ms.battingTeamIn(n)} Inn';
            return Tab(text: label);
          }).toList(),
        ),
      ),
      body: Column(
        children: [
          if (ms.matchOver)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
              color: cp.goldSoft,
              child: Text(
                ms.matchResult,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: cp.gold,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: innings
                  .map((e) => _InningsCard(
                        innings: e.$1,
                        inningsNum: e.$2,
                        ms: ms,
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _InningsCard extends StatefulWidget {
  final Innings innings;
  final int inningsNum;
  final MatchState ms;

  const _InningsCard({
    required this.innings,
    required this.inningsNum,
    required this.ms,
  });

  @override
  State<_InningsCard> createState() => _InningsCardState();
}

class _InningsCardState extends State<_InningsCard> {
  Innings get innings => widget.innings;
  int get inningsNum => widget.inningsNum;
  MatchState get ms => widget.ms;

  String get _battingTeam => ms.battingTeamIn(inningsNum);
  String get _bowlingTeam => ms.bowlingTeamIn(inningsNum);
  int get _setSize => ms.setup.setSize;
  bool get _isHundred => ms.setup.isHundred;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _summaryBar(),
              if (innings.overHistory.isNotEmpty) ...[
                const SizedBox(height: 14),
                _sectionLabel(_isHundred ? 'RUNS PER SET' : 'RUNS PER OVER'),
                const SizedBox(height: 6),
                _OverRunsChart(overHistory: innings.overHistory),
              ],
              const SizedBox(height: 14),
              _sectionLabel('BATTING — $_battingTeam'),
              const SizedBox(height: 6),
              _battingTable(),
              const SizedBox(height: 16),
              _sectionLabel('BOWLING — $_bowlingTeam'),
              const SizedBox(height: 6),
              _bowlingTable(),
              const SizedBox(height: 16),
              _extrasSummary(),
              if (innings.fallOfWickets.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionLabel('FALL OF WICKETS'),
                const SizedBox(height: 6),
                _fowSection(),
              ],
              if (innings.partnerships.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionLabel('PARTNERSHIPS'),
                const SizedBox(height: 6),
                _partnershipTable(),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryBar() {
    final cs = context.cs;
    final cp = context.cp;
    final String oversLine;
    if (_isHundred) {
      oversLine = '${innings.balls} / 100 balls';
    } else if (ms.setup.isTest) {
      oversLine =
          '${innings.oversDisplay} overs${innings.declared ? " (dec)" : ""}';
    } else {
      oversLine =
          '${innings.oversDisplay} / ${ms.setup.effectiveOvers} overs';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              _battingTeam,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '${innings.totalRuns}/${innings.wickets}${innings.declared ? "d" : ""}',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 36,
                fontWeight: FontWeight.bold,
                fontFeatures: kTabularNumbers,
              ),
            ),
            Text(
              oversLine,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 13,
                fontFeatures: kTabularNumbers,
              ),
            ),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              'Extras: ${innings.totalExtras}',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.75),
                fontSize: 13,
                fontFeatures: kTabularNumbers,
              ),
            ),
            Text(
              'W:${innings.wides}  NB:${innings.noBalls}  B:${innings.byes}  LB:${innings.legByes}',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.45),
                fontSize: 11,
                fontFeatures: kTabularNumbers,
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
        text,
        style: TextStyle(
          color: context.cp.accent,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      );

  Widget _battingTable() {
    final played = innings.battingTeamPlayers
        .where((p) => p.battingPosition > 0)
        .toList()
      ..sort((a, b) => a.battingPosition.compareTo(b.battingPosition));
    return _tableContainer(
      header: ['Batter', 'Dismissal', 'R', 'B', '4s', '6s', 'SR'],
      widths: const {
        0: FlexColumnWidth(2.2),
        1: FlexColumnWidth(2.5),
        2: FlexColumnWidth(0.8),
        3: FlexColumnWidth(0.8),
        4: FlexColumnWidth(0.7),
        5: FlexColumnWidth(0.7),
        6: FlexColumnWidth(1.2),
      },
      rows: played.map((p) {
        final sr = p.ballsFaced == 0
            ? '0.0'
            : (p.runsScored / p.ballsFaced * 100).toStringAsFixed(1);
        final idx = innings.battingTeamPlayers.indexOf(p);
        final isStriker = idx == innings.strikerIndex && !innings.isComplete;
        final isNonStriker =
            idx == innings.nonStrikerIndex && !innings.isComplete;
        final String status;
        if (p.isOut) {
          status = p.dismissalInfo;
        } else if (p.dismissalInfo.isNotEmpty) {
          status = p.dismissalInfo;
        } else if (isStriker) {
          status = 'batting *';
        } else {
          status = 'not out';
        }
        final active = isStriker || isNonStriker;
        return [
          _playerNameCell(p, bold: active),
          _cell(status, small: true, muted: !p.isOut),
          _cell('${p.runsScored}', bold: true),
          _cell('${p.ballsFaced}'),
          _cell('${p.fours}'),
          _cell('${p.sixes}'),
          _cell(sr),
        ];
      }).toList(),
    );
  }

  Widget _bowlingTable() {
    final bowled = innings.bowlingTeamPlayers
        .where((p) => p.bowlingPosition > 0)
        .toList()
      ..sort((a, b) => a.bowlingPosition.compareTo(b.bowlingPosition));
    final ovHeader = _isHundred ? 'Balls' : 'O';
    return _tableContainer(
      header: ['Bowler', ovHeader, 'M', 'R', 'W', 'Eco'],
      widths: const {
        0: FlexColumnWidth(2.5),
        1: FlexColumnWidth(1),
        2: FlexColumnWidth(0.8),
        3: FlexColumnWidth(0.8),
        4: FlexColumnWidth(0.8),
        5: FlexColumnWidth(1.2),
      },
      rows: bowled.map((p) {
        final eco = p.ballsBowled == 0
            ? '0.0'
            : (p.runsConceded / (p.ballsBowled / _setSize)).toStringAsFixed(1);
        final oDisplay =
            _isHundred ? '${p.ballsBowled}' : p.setsString(_setSize);
        return [
          _playerNameCell(p),
          _cell(oDisplay),
          _cell('${p.maidens}'),
          _cell('${p.runsConceded}'),
          _cell('${p.wicketsTaken}', bold: true),
          _cell(eco),
        ];
      }).toList(),
    );
  }

  Widget _tableContainer({
    required List<String> header,
    required Map<int, TableColumnWidth> widths,
    required List<List<Widget>> rows,
  }) {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Table(
          columnWidths: widths,
          children: [
            TableRow(
              decoration: BoxDecoration(color: cp.tableHeader),
              children: header
                  .map((h) => Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 7),
                        child: Text(
                          h,
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.6),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ))
                  .toList(),
            ),
            ...rows.asMap().entries.map((e) => TableRow(
                  decoration: BoxDecoration(
                    color:
                        e.key.isEven ? Colors.transparent : cp.tableRowAlt,
                  ),
                  children: e.value,
                )),
          ],
        ),
      ),
    );
  }

  Widget _cell(String text,
          {bool bold = false, bool small = false, bool muted = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: muted
                ? context.cs.onSurface.withValues(alpha: 0.55)
                : context.cs.onSurface,
            fontSize: small ? 11 : 12,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            fontFeatures: kTabularNumbers,
          ),
        ),
      );

  Widget _playerNameCell(Player p, {bool bold = false}) {
    final playerBadges = p.badges;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            p.name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: bold ? context.cp.accent : context.cs.onSurface,
              fontSize: 12,
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
          if (playerBadges.isNotEmpty) ...[
            const SizedBox(height: 3),
            Wrap(
              spacing: 3,
              children: playerBadges
                  .map((b) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: b.color.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          b.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _extrasSummary() {
    final cp = context.cp;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _extraChip('Wides', innings.wides, cp.wide),
          _extraChip('No Balls', innings.noBalls, cp.noBall),
          _extraChip('Byes', innings.byes, cp.bye),
          _extraChip('Leg Byes', innings.legByes, cp.legBye),
          _extraChip('Total', innings.totalExtras, cp.accent),
        ],
      ),
    );
  }

  Widget _fowSection() {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: innings.fallOfWickets.map((fow) {
          final String overLabel;
          if (_isHundred) {
            overLabel = '${fow.balls} balls';
          } else {
            final ov = fow.balls ~/ _setSize;
            final ball = fow.balls % _setSize;
            overLabel = '$ov.$ball ov';
          }
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: cp.wicket.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cp.wicket.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${fow.wicketNumber}-${fow.score}',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  fow.batsmanName,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.65),
                    fontSize: 11,
                  ),
                ),
                Text(
                  overLabel,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.45),
                    fontSize: 10,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _partnershipTable() {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Column(
        children: innings.partnerships.asMap().entries.map((e) {
          final idx = e.key;
          final p = e.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              border: idx > 0
                  ? Border(top: BorderSide(color: cs.outlineVariant))
                  : null,
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  '${p.bat1Name}\n${p.bat1Runs}(${p.bat1Balls})',
                  style: TextStyle(
                    color: cp.four,
                    fontSize: 12,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  '${p.totalRuns}(${p.totalBalls})',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${p.bat2Name}\n${p.bat2Runs}(${p.bat2Balls})',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: cp.four,
                    fontSize: 12,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
            ]),
          );
        }).toList(),
      ),
    );
  }

  Widget _extraChip(String label, int val, Color color) => Column(children: [
        Text(
          label,
          style: TextStyle(
            color: context.cs.onSurface.withValues(alpha: 0.55),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$val',
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            fontFeatures: kTabularNumbers,
          ),
        ),
      ]);
}

// ── Animated Over-by-Over Manhattan Chart ─────────────────────────────────────

class _OverRunsChart extends StatefulWidget {
  final List<List<String>> overHistory;

  const _OverRunsChart({required this.overHistory});

  @override
  State<_OverRunsChart> createState() => _OverRunsChartState();
}

class _OverRunsChartState extends State<_OverRunsChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();
    _progress = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    final data = widget.overHistory.map((over) {
      var runs = 0;
      var wickets = 0;
      for (final token in over) {
        runs += Innings.ballTokenRuns(token);
        final u = token.toUpperCase();
        if (u == 'W' || u.endsWith('+W')) wickets++;
      }
      return (runs: runs, wickets: wickets);
    }).toList();

    final maxRuns =
        math.max(6, data.fold<int>(0, (m, d) => math.max(m, d.runs)));

    return Container(
      height: 120,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: AnimatedBuilder(
        animation: _progress,
        builder: (_, __) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(data.length, (i) {
            final item = data[i];
            final frac = (item.runs / maxRuns) * _progress.value;
            final barColor = item.wickets > 0
                ? cp.wicket
                : item.runs >= 10
                    ? cp.six
                    : cp.accent;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (item.runs > 0)
                      Text(
                        '${item.runs}',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.6),
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          fontFeatures: kTabularNumbers,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Container(
                      height: math.max(3.0, 62.0 * frac),
                      decoration: BoxDecoration(
                        color: barColor.withValues(alpha: 0.85),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(3)),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.4),
                        fontSize: 8,
                        fontFeatures: kTabularNumbers,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
