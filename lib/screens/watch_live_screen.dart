import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../database/app_database.dart';
import '../models.dart';
import '../tournament_models.dart';
import '../services/live_session_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pulsing_dot.dart';
import '../widgets/tap_scale.dart';

// ── Entry screen ──────────────────────────────────────────────────────────────

/// Entry point for spectators: accepts a 6-character live code and streams
/// real-time score ticks from Firestore published by [LiveSessionService].
class WatchLiveScreen extends StatefulWidget {
  const WatchLiveScreen({super.key});
  @override
  State<WatchLiveScreen> createState() => _WatchLiveScreenState();
}

class _WatchLiveScreenState extends State<WatchLiveScreen>
    with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  late final AnimationController _radarCtrl;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _radarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _radarCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _ctrl.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-character code');
      return;
    }
    setState(() { _loading = true; _error = null; });
    final exists = await LiveSessionService.sessionExists(code);
    if (!mounted) return;
    if (!exists) {
      setState(() { _loading = false; _error = 'Code not found. Check with the scorer.'; });
      return;
    }
    setState(() => _loading = false);
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => _LiveDisplayScreen(code: code)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    return Scaffold(
      appBar: AppBar(title: const Text('Watch Live')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: AnimatedBuilder(
                    animation: _radarCtrl,
                    builder: (_, __) => Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final offset in [0.0, 0.5])
                          Builder(builder: (_) {
                            final t = (_radarCtrl.value + offset) % 1.0;
                            return Transform.scale(
                              scale: 0.65 + t * 0.75,
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: cp.accent
                                        .withValues(alpha: (1 - t) * 0.6),
                                    width: 2,
                                  ),
                                ),
                              ),
                            );
                          }),
                        Icon(Icons.wifi_tethering, color: cp.accent, size: 42),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Enter Live Code',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ask the scorer for the 6-character code',
                  style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.55), fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                    fontFeatures: kTabularNumbers,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '······',
                    hintStyle: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.24),
                      fontSize: 28,
                      letterSpacing: 8,
                    ),
                    filled: true,
                    fillColor: cs.surface,
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: cp.cardBorder),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: cp.accent, width: 2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    errorText: _error,
                    errorStyle: TextStyle(color: cp.negative),
                  ),
                  onSubmitted: (_) => _join(),
                ),
                const SizedBox(height: 24),
                TapScale(
                  onTap: _loading ? null : _join,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _join,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      child: _loading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: cs.onPrimary,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Watch'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Live display ──────────────────────────────────────────────────────────────

class _LiveDisplayScreen extends StatelessWidget {
  final String code;
  const _LiveDisplayScreen({required this.code});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: LiveSessionService.watchSession(code),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Scaffold(
                  body: Center(
                child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
          );
        }
        final data = snap.data?.data();
        if (data == null) {
          return _errorScaffold(context, 'Session not found.');
        }

        final type = data['type'] as String? ?? 'match';
        final isActive = data['isActive'] as bool? ?? false;
        final hostName = data['hostName'] as String? ?? 'Host';
        final title = data['tournamentTitle'] as String?;

        final tickJson = data['liveTick'] as Map<String, dynamic>?;

        if (type == 'match') {
          final msJson = data['matchState'] as Map<String, dynamic>?;
          if (msJson == null) return _errorScaffold(context, 'No match data.');
          final ms = AppDatabase.matchStateFromJson(msJson);
          return _MatchLiveScaffold(
            ms: ms,
            tick: tickJson,
            hostName: hostName,
            isActive: isActive,
            code: code,
          );
        }

        // Tournament / series
        final tJson = data['tournamentState'] as Map<String, dynamic>?;
        if (tJson == null) return _errorScaffold(context, 'No tournament data.');
        final tournament = AppDatabase.tournamentFromJson(type, tJson);
        if (tournament == null) return _errorScaffold(context, 'Unknown session type.');

        final currentMatchJson = data['currentMatchState'] as Map<String, dynamic>?;
        final currentMatch = currentMatchJson != null
            ? AppDatabase.matchStateFromJson(currentMatchJson)
            : null;

        return _TournamentLiveScaffold(
          tournament: tournament,
          currentMatch: currentMatch,
          tick: tickJson,
          hostName: hostName,
          title: title,
          isActive: isActive,
          code: code,
        );
      },
    );
  }

  static Widget _errorScaffold(BuildContext context, String msg) => Scaffold(
        appBar: AppBar(title: const Text('Watch Live')),
        body: Center(
          child: Text(msg,
              style: TextStyle(
                  color: context.cs.onSurface.withValues(alpha: 0.6),
                  fontSize: 16)),
        ),
      );
}

// ── Match live scaffold ───────────────────────────────────────────────────────

class _MatchLiveScaffold extends StatelessWidget {
  final MatchState ms;
  final Map<String, dynamic>? tick;
  final String hostName;
  final bool isActive;
  final String code;

  const _MatchLiveScaffold({
    required this.ms,
    required this.tick,
    required this.hostName,
    required this.isActive,
    required this.code,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
          appBar: AppBar(
            iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
          title: Row(children: [
            if (isActive) ...[
              const PulsingDot(),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                '${ms.setup.team1Name} vs ${ms.setup.team2Name}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          bottom: TabBar(
            labelColor: Theme.of(context).colorScheme.primary,
            unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54),
            indicatorColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Live Score'),
              Tab(text: 'Scorecard'),
              Tab(text: 'Squad'),
            ],
          ),
        ),
        body: TabBarView(children: [
          _LiveScoreTab(ms: ms, tick: tick, isActive: isActive),
          _ScorecardTab(ms: ms),
          _SquadTab(teams: [
            _TeamSquad(ms.setup.team1Name, ms.team1Players),
            _TeamSquad(ms.setup.team2Name, ms.team2Players),
          ]),
        ]),
      ),
    );
  }
}

// ── Tournament live scaffold ──────────────────────────────────────────────────

class _TournamentLiveScaffold extends StatelessWidget {
  final AnyTournament tournament;
  final MatchState? currentMatch;
  final Map<String, dynamic>? tick;
  final String hostName;
  final String? title;
  final bool isActive;
  final String code;

  const _TournamentLiveScaffold({
    required this.tournament,
    required this.currentMatch,
    required this.tick,
    required this.hostName,
    required this.title,
    required this.isActive,
    required this.code,
  });

  String get _displayTitle {
    if (title != null) return title!;
    return switch (tournament) {
      SeriesHolder h =>
        '${h.state.teams[0].name} vs ${h.state.teams[1].name} Series',
      TriSeriesHolder _ => 'Tri-Series',
      BigTournamentHolder _ => 'Tournament',
      MultiFormatSeriesHolder h =>
        '${h.state.team1Name} vs ${h.state.team2Name}',
      InternationalCupHolder h => h.state.title,
    };
  }

  List<TournamentTeam> get _teams => switch (tournament) {
        SeriesHolder h => h.state.teams,
        TriSeriesHolder h => h.state.teams,
        BigTournamentHolder h => h.state.teams,
        MultiFormatSeriesHolder h => h.state.teams,
        InternationalCupHolder h => h.state.teams,
      };

  @override
  Widget build(BuildContext context) {
    final isOver = switch (tournament) {
      SeriesHolder h => h.state.isComplete,
      TriSeriesHolder h => h.state.isComplete,
      BigTournamentHolder h => h.state.isComplete,
      MultiFormatSeriesHolder h => h.state.isComplete,
      InternationalCupHolder h => h.state.isComplete,
    };

    return DefaultTabController(
      length: 5,
      child: Scaffold(
          appBar: AppBar(
            iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
          title: Row(children: [
            if (isActive && !isOver) ...[
              const PulsingDot(),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(_displayTitle,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                  overflow: TextOverflow.ellipsis),
            ),
          ]),
          bottom: TabBar(
            labelColor: Theme.of(context).colorScheme.primary,
            unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54),
            indicatorColor: Theme.of(context).colorScheme.primary,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'Score'),
              Tab(text: 'Points Table'),
              Tab(text: 'Stats'),
              Tab(text: 'Matches'),
              Tab(text: 'Squad'),
            ],
          ),
        ),
        body: TabBarView(children: [
          currentMatch != null
              ? _LiveScoreTab(ms: currentMatch!, tick: tick, isActive: isActive)
              : _NoMatchInProgress(isOver: isOver, tournament: tournament),
          _PointsTableTab(tournament: tournament),
          _StatsTab(tournament: tournament),
          _MatchesTab(tournament: tournament),
          _SquadTab(
              teams: _teams
                  .map((t) => _TeamSquad(t.name, t.players.map((pi) {
                        final p = Player(pi.name,
                            role: pi.role,
                            bowlerType: pi.bowlerType,
                            isCaptain: pi.isCaptain,
                            isWicketKeeper: pi.isWicketKeeper);
                        return p;
                      }).toList()))
                  .toList()),
        ]),
      ),
    );
  }
}

// ── Live Score tab ────────────────────────────────────────────────────────────

class _LiveScoreTab extends StatefulWidget {

  final MatchState ms;
  final Map<String, dynamic>? tick; // compact tick — preferred for instant updates
  final bool isActive;
  const _LiveScoreTab({required this.ms, required this.tick, required this.isActive});
  @override
  State<_LiveScoreTab> createState() => __LiveScoreTabState();
}

class __LiveScoreTabState extends State<_LiveScoreTab> {
  MatchState get ms => widget.ms;
  Map<String, dynamic>? get tick => widget.tick;
  bool get isActive => widget.isActive;


  @override
  Widget build(BuildContext context) {
    final t = tick;
    if (t != null) return _buildFromTick(t);
    return _buildFromMs();
  }

  // ── Tick-based build (fast path: ~300 byte payload already at viewer) ────────

  Widget _buildFromTick(Map<String, dynamic> t) {
    final runs = t['r'] as int? ?? 0;
    final wickets = t['w'] as int? ?? 0;
    final balls = t['b'] as int? ?? 0;
    final setSize = t['ss'] as int? ?? 6;
    final target = t['tg'] as int? ?? 0;
    final bpi = t['bpi'] as int? ?? 120;
    final ci = t['ci'] as int? ?? 1;
    final matchOver = t['mo'] as bool? ?? false;
    final matchResult = t['mr'] as String? ?? '';
    final team1 = t['t1'] as String? ?? '';
    final team2 = t['t2'] as String? ?? '';
    final tbf = t['tbf'] as bool? ?? true;
    final foe = t['foe'] as bool? ?? false;
    final sx = t['sx'] as Map?;
    final nsx = t['nsx'] as Map?;
    final bw = t['bw'] as Map?;
    final ballLog = (t['bl'] as List?)?.cast<String>() ?? <String>[];

    final isSecond = ci == 2 || ci == 4;
    final bool t1Batting = switch (ci) {
      1 => tbf,
      2 => !tbf,
      3 => foe ? !tbf : tbf,
      4 => foe ? tbf : !tbf,
      _ => tbf,
    };
    final battingTeam = t1Batting ? team1 : team2;
    final overs = balls ~/ setSize;
    final rem = balls % setSize;
    final isHundred = setSize == 5;

    final crr =
        balls > 0 ? (runs * setSize / balls).toStringAsFixed(2) : '0.00';
    String rrr = '—';
    if (isSecond && target > 0) {
      final left = bpi - balls;
      if (left > 0) {
        final needed = target - runs;
        rrr = needed <= 0
            ? '0.00'
            : (needed * setSize / left).toStringAsFixed(2);
      }
    }

    final sxName = sx?['n'] as String? ?? '';
    final sxRuns = sx?['r'] as int? ?? 0;
    final sxBalls = sx?['b'] as int? ?? 0;
    final nsxName = nsx?['n'] as String? ?? '';
    final nsxRuns = nsx?['r'] as int? ?? 0;
    final nsxBalls = nsx?['b'] as int? ?? 0;
    final bwName = bw?['n'] as String? ?? '';
    final bwWickets = bw?['w'] as int? ?? 0;
    final bwRuns = bw?['r'] as int? ?? 0;
    final bwBalls = bw?['b'] as int? ?? 0;
    final bwOv = '${bwBalls ~/ setSize}.${bwBalls % setSize}';
    final cp = context.cp;
    final cs = context.cs;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (matchOver) _resultBanner(matchResult),
        if (!matchOver && !isActive)
          _infoBanner('Session ended — showing last known score'),
        const SizedBox(height: 12),

        _card(child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(battingTeam,
                style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.72),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            Text('BATTING', style: TextStyle(color: cp.accent, fontSize: 10, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                '$runs/$wickets',
                key: ValueKey('$runs-$wickets'),
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 44,
                  fontWeight: FontWeight.bold,
                  height: 1,
                  fontFeatures: kTabularNumbers,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                isHundred ? '($balls balls)' : '($overs.$rem ov)',
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.55),
                  fontSize: 16,
                  fontFeatures: kTabularNumbers,
                ),
              ),
            ),
          ]),
          if (isSecond && target > 0) ...[
            const SizedBox(height: 6),
            Text(
              'Need ${target - runs} off ${_ballsToOvers(bpi - balls, setSize)} ${bpi - balls == 1 ? "ball" : "balls"}',
              style: TextStyle(color: cp.gold, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 6),
          Row(children: [
            Text('CRR: $crr',
                style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 12,
                    fontFeatures: kTabularNumbers)),
            if (isSecond && target > 0) ...[
              const SizedBox(width: 16),
              Text('RRR: $rrr',
                  style: TextStyle(
                      color: cp.gold,
                      fontSize: 12,
                      fontFeatures: kTabularNumbers)),
            ],
          ]),
        ])),
        const SizedBox(height: 10),

        _card(
          label: 'BATTING',
          child: Column(children: [
            _tickBatterRow(sxName, sxRuns, sxBalls, isStriker: true),
            Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 16),
            _tickBatterRow(nsxName, nsxRuns, nsxBalls, isStriker: false),
          ]),
        ),
        const SizedBox(height: 10),

        _card(
          label: 'BOWLING',
          child: Row(children: [
            Expanded(child: Text(bwName,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600))),
            Text('$bwWickets/$bwRuns',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Text('($bwOv ov)', style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 10),

        if (ballLog.isNotEmpty)
          _card(
            label: 'THIS OVER',
            child: Wrap(spacing: 6, runSpacing: 6,
                children: ballLog.map((b) => _ballChip(b)).toList()),
          ),
      ]),
    );
  }

  Widget _tickBatterRow(String name, int runs, int balls, {required bool isStriker}) =>
      Row(children: [
        SizedBox(
          width: 16,
          child: Text(isStriker ? '●' : '',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 10)),
        ),
        Expanded(child: Text(name,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600))),
        Text('$runs',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(width: 4),
        Text('(${balls}b)', style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
      ]);

  // ── MatchState-based build (fallback for sessions without liveTick) ──────────

  Widget _buildFromMs() {
    final inn = ms.currentInningsObj;
    final isSecond = ms.currentInnings == 2 || ms.currentInnings == 4;
    final target = ms.target;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ms.matchOver) _resultBanner(ms.matchResult),
        if (!ms.matchOver && !isActive)
          _infoBanner('Session ended — showing last known score'),
        const SizedBox(height: 12),

        // Score card
        _card(child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(ms.battingTeamName,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            Text('BATTING', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 10)),
          ]),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${inn.totalRuns}/${inn.wickets}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 44,
                    fontWeight: FontWeight.bold,
                    height: 1)),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('(${inn.oversDisplay} ov)',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 16)),
            ),
          ]),
          if (isSecond && target > 0) ...[
            const SizedBox(height: 6),
            _targetRow(ms, inn, target),
          ],
          const SizedBox(height: 6),
          Row(children: [
            Text('CRR: ${_crr(inn)}',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
            if (isSecond && target > 0) ...[
              const SizedBox(width: 16),
              Text('RRR: ${_rrr(ms, inn, target)}',
                  style: const TextStyle(color: Colors.amber, fontSize: 12)),
            ],
          ]),
        ])),
        const SizedBox(height: 10),

        // Batters
        _card(
          label: 'BATTING',
          child: Column(children: [
            _batterRow(inn.striker, isStriker: true),
            Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 16),
            _batterRow(inn.nonStriker, isStriker: false),
          ]),
        ),
        const SizedBox(height: 10),

        // Current bowler
        _card(
          label: 'BOWLING',
          child: _bowlerRow(inn.currentBowler),
        ),
        const SizedBox(height: 10),

        // Ball log
        if (inn.ballLog.isNotEmpty)
          _card(
            label: 'THIS OVER',
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: inn.ballLog.map((b) => _ballChip(b)).toList(),
            ),
          ),
      ]),
    );
  }

  Widget _resultBanner(String result) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.amber.shade900.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
        ),
        child: Text(result,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.amber,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
      );

  Widget _infoBanner(String msg) => Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(msg,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 12)),
      );

  Widget _targetRow(MatchState ms, Innings inn, int target) {
    final ballsLeft = ms.setup.ballsPerInnings - inn.balls;
    final runsNeeded = target - inn.totalRuns;
    return Text(
      'Need $runsNeeded off ${_ballsToOvers(ballsLeft, ms.setup.setSize)} ${ballsLeft == 1 ? "ball" : "balls"}',
      style: TextStyle(color: context.cp.gold, fontWeight: FontWeight.w600),
    );
  }

  Widget _batterRow(Player p, {required bool isStriker}) => Row(children: [
        SizedBox(
          width: 16,
          child: Text(isStriker ? '●' : '',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 10)),
        ),
        Expanded(
          child: Text(
            p.name + (p.isCaptain ? ' (c)' : '') + (p.isWicketKeeper ? ' †' : ''),
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        Text('${p.runsScored}',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(width: 4),
        Text('(${p.ballsFaced}b)',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
      ]);

  Widget _bowlerRow(Player p) => Row(children: [
        Expanded(
          child: Text(p.name,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        Text('${p.wicketsTaken}/${p.runsConceded}',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface, fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Text('(${_bowlerOvers(p)} ov)',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
      ]);

  Widget _ballChip(String b) {
    final cp = context.cp;
    final u = b.toUpperCase();
    final Color bg;
    if (u == 'W' || u.endsWith('+W')) {
      bg = cp.wicket;
    } else if (u == '4') {
      bg = cp.four;
    } else if (u == '6') {
      bg = cp.six;
    } else if (u.startsWith('WD')) {
      bg = cp.wide;
    } else if (u.startsWith('NB')) {
      bg = cp.noBall;
    } else if (u.startsWith('B') || u.startsWith('LB')) {
      bg = cp.bye;
    } else {
      bg = Colors.grey.shade700;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Text(b,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              fontFeatures: kTabularNumbers)),
    );
  }

  Widget _card({String? label, required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (label != null) ...[
            Text(label,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4)),
            const SizedBox(height: 10),
          ],
          child,
        ]),
      );

  String _crr(Innings inn) {
    if (inn.balls == 0) return '0.00';
    return (inn.totalRuns * ms.setup.setSize / inn.balls).toStringAsFixed(2);
  }

  String _rrr(MatchState ms, Innings inn, int target) {
    final ballsLeft = ms.setup.ballsPerInnings - inn.balls;
    if (ballsLeft <= 0) return '—';
    final needed = target - inn.totalRuns;
    if (needed <= 0) return '0.00';
    return (needed * ms.setup.setSize / ballsLeft).toStringAsFixed(2);
  }

  String _bowlerOvers(Player p) => p.setsString(ms.setup.setSize);

  String _ballsToOvers(int balls, [int setSize = 6]) {
    if (setSize == 5) return '$balls';
    final ov = balls ~/ setSize;
    final b = balls % setSize;
    return b == 0 ? '$ov ov' : '$ov.$b ov';
  }
}


// ── Scorecard tab ─────────────────────────────────────────────────────────────

class _ScorecardTab extends StatelessWidget {
  final MatchState ms;
  const _ScorecardTab({required this.ms});

  @override
  Widget build(BuildContext context) {
    final setSize = ms.setup.setSize;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        _InningsCard(
            label: '${ms.battingTeamIn(1)} — 1st Innings',
            inn: ms.innings1,
            setSize: setSize),
        if (ms.currentInnings >= 2) ...[
          const SizedBox(height: 14),
          _InningsCard(
              label: '${ms.battingTeamIn(2)} — 2nd Innings',
              inn: ms.innings2,
              setSize: setSize),
        ],
        if (ms.innings3 != null) ...[
          const SizedBox(height: 14),
          _InningsCard(
              label: '${ms.battingTeamIn(3)} — 3rd Innings',
              inn: ms.innings3!,
              setSize: setSize),
        ],
        if (ms.innings4 != null) ...[
          const SizedBox(height: 14),
          _InningsCard(
              label: '${ms.battingTeamIn(4)} — 4th Innings',
              inn: ms.innings4!,
              setSize: setSize),
        ],
      ]),
    );
  }
}

class _InningsCard extends StatefulWidget {
  final String label;
  final Innings inn;
  final int setSize;
  const _InningsCard({
    required this.label,
    required this.inn,
    required this.setSize,
  });
  @override
  State<_InningsCard> createState() => __InningsCardState();
}

class __InningsCardState extends State<_InningsCard> {
  String get label => widget.label;
  Innings get inn => widget.inn;
  int get setSize => widget.setSize;


  @override
  Widget build(BuildContext context) {
    final batted = inn.battingTeamPlayers
        .where((p) => p.battingPosition > 0)
        .toList()
        ..sort((a, b) => a.battingPosition.compareTo(b.battingPosition));
    final bowled = inn.bowlingTeamPlayers
        .where((p) => p.bowlingPosition > 0)
        .toList()
        ..sort((a, b) => a.bowlingPosition.compareTo(b.bowlingPosition));

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Text(label,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
        // Batting header
        _tableHeader(['BATTER', 'R', 'B', '4s', '6s', 'SR']),
        ...batted.map((p) => _batterTableRow(p)),
        Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Expanded(child: Text('Extras',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12))),
            Text('${inn.totalExtras}',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
          ]),
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Expanded(child: Text('Total',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold, fontSize: 13))),
            Text(
              setSize == 5
                  ? '${inn.totalRuns}/${inn.wickets} (${inn.balls} balls)'
                  : '${inn.totalRuns}/${inn.wickets} (${inn.oversDisplay} ov)',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 13),
            ),
          ]),
        ),
        if (bowled.isNotEmpty) ...[
          Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
          _tableHeader([
            'BOWLER',
            setSize == 5 ? 'B' : 'O',
            'M',
            'R',
            'W',
            'Econ'
          ]),
          ...bowled.map((p) => _bowlerTableRow(p)),
        ],
      ]),
    );
  }

  Widget _tableHeader(List<String> cols) => Container(
        color: context.cp.tableHeader,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(children: [
          Expanded(child: Text(cols[0],
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10, fontWeight: FontWeight.bold))),
          ...cols.skip(1).map((c) => SizedBox(
                width: 36,
                child: Text(c,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10, fontWeight: FontWeight.bold)),
              )),
        ]),
      );

  Widget _batterTableRow(Player p) {
    final sr = p.ballsFaced > 0
        ? (p.runsScored * 100 / p.ballsFaced).toStringAsFixed(1)
        : '-';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.name + (p.isCaptain ? ' (c)' : '') + (p.isWicketKeeper ? ' †' : ''),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis),
          if (p.dismissalInfo.isNotEmpty)
            Text(p.dismissalInfo,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10),
                overflow: TextOverflow.ellipsis),
        ])),
        _cell('${p.runsScored}', bold: true),
        _cell('${p.ballsFaced}'),
        _cell('${p.fours}'),
        _cell('${p.sixes}'),
        _cell(sr),
      ]),
    );
  }

  Widget _bowlerTableRow(Player p) {
    final overs =
        setSize == 5 ? '${p.ballsBowled}' : p.setsString(setSize);
    final econ = p.ballsBowled > 0
        ? (p.runsConceded / (p.ballsBowled / setSize)).toStringAsFixed(1)
        : '-';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(children: [
        Expanded(child: Text(p.name,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis)),
        _cell(overs),
        _cell('${p.maidens}'),
        _cell('${p.runsConceded}'),
        _cell('${p.wicketsTaken}', bold: true),
        _cell(econ),
      ]),
    );
  }

  Widget _cell(String v, {bool bold = false}) => SizedBox(
        width: 36,
        child: Text(v,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: bold
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                fontSize: 12,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontFeatures: kTabularNumbers)),
      );
}


// ── Points Table tab ──────────────────────────────────────────────────────────

class _PointsTableTab extends StatefulWidget {

  final AnyTournament tournament;
  const _PointsTableTab({required this.tournament});
  @override
  State<_PointsTableTab> createState() => __PointsTableTabState();
}

class __PointsTableTabState extends State<_PointsTableTab> {
  AnyTournament get tournament => widget.tournament;


  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: switch (tournament) {
        SeriesHolder h => _seriesTable(h.state),
        TriSeriesHolder h => _triSeriesTable(h.state),
        BigTournamentHolder h => _bigTable(h.state),
        MultiFormatSeriesHolder h => _mfsTable(h.state),
        InternationalCupHolder h => _cupTable(h.state),
      },
    );
  }

  Widget _seriesTable(SeriesState s) {
    final t1wins = s.matches.where((m) => m.result?.winnerName == s.teams[0].name).length;
    final t2wins = s.matches.where((m) => m.result?.winnerName == s.teams[1].name).length;
    final played = s.matches.where((m) => m.result != null).length;
    return _tableCard('Series Standings', [
      _standingHeader(),
      _standingRow(s.teams[0].name, t1wins, played - t1wins - (played - t1wins - t2wins), played - t1wins - t2wins, t1wins * 2),
      _standingRow(s.teams[1].name, t2wins, played - t2wins - (played - t1wins - t2wins), played - t1wins - t2wins, t2wins * 2),
    ]);
  }

  Widget _triSeriesTable(TriSeriesState s) {
    final standings = s.standings;
    return _tableCard('League Standings', [
      _standingHeader(),
      ...standings.map((st) => _standingRow(
            st.teamName, st.won, st.lost, st.tied, st.points,
            nrr: st.nrr.toStringAsFixed(3))),
    ]);
  }

  Widget _bigTable(BigTournamentState s) {
    final groups = s.phase1Groups;
    final cols = <Widget>[];
    for (int gi = 0; gi < groups.length; gi++) {
      final label = groups.length == 1
          ? 'Standings'
          : 'Group ${String.fromCharCode(65 + gi)}';
      final standings = groups[gi].computedStandings(s.overs * (s.format == MatchFormat.hundred ? 5 : 6));
      cols.add(_tableCard(label, [
        _standingHeader(),
        ...standings.map((st) => _standingRow(
              st.teamName, st.won, st.lost, st.tied, st.points,
              nrr: st.nrr.toStringAsFixed(3))),
      ]));
      if (gi < groups.length - 1) cols.add(const SizedBox(height: 14));
    }
    return Column(children: cols);
  }

  Widget _cupTable(InternationalCupState s) {
    final groups = [...s.phase1Groups, ...?s.phase2Groups];
    final cols = <Widget>[];
    for (final g in groups) {
      final standings = g.computedStandings(s.ballsPerInnings);
      cols.add(_tableCard(g.name, [
        _standingHeader(),
        ...standings.map((st) => _standingRow(
              st.teamName, st.won, st.lost, st.tied, st.points,
              nrr: st.nrr.toStringAsFixed(3))),
      ]));
      cols.add(const SizedBox(height: 14));
    }
    return Column(children: cols);
  }

  Widget _mfsTable(MultiFormatSeriesState s) {
    final t1 = s.teams[0].name;
    final t2 = s.teams[1].name;
    final rows = s.segments.map((seg) {
      final t1w = seg.matches.where((m) => m.result?.winnerName == t1).length;
      final t2w = seg.matches.where((m) => m.result?.winnerName == t2).length;
      final played = seg.matches.where((m) => m.result != null).length;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(seg.formatLabel,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12))),
          Text('$t1w – $t2w',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          Text('($played played)',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11)),
        ]),
      );
    });
    return _tableCard('Series Scores', rows.toList());
  }

  Widget _tableCard(String title, List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Text(title,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 13)),
          ),
          Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
          ...children.map((c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: c)),
          const SizedBox(height: 8),
        ]),
      );

  Widget _standingHeader() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text('Team',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11, fontWeight: FontWeight.bold))),
          for (final h in ['P', 'W', 'L', 'T', 'Pts'])
            SizedBox(
              width: 32,
              child: Text(h,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          const SizedBox(width: 52),
        ]),
      );

  Widget _standingRow(String name, int w, int l, int t, int pts, {String? nrr}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(name,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13),
              overflow: TextOverflow.ellipsis)),
          for (final v in [w + l + t, w, l, t, pts])
            SizedBox(
              width: 32,
              child: Text('$v',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: v == pts ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: v == pts ? FontWeight.bold : FontWeight.normal)),
            ),
          SizedBox(
            width: 52,
            child: Text(nrr != null ? 'NRR $nrr' : '',
                textAlign: TextAlign.end,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10)),
          ),
        ]),
      );
}


// ── Matches tab ───────────────────────────────────────────────────────────────

class _MatchesTab extends StatelessWidget {
  final AnyTournament tournament;
  const _MatchesTab({required this.tournament});

  List<TournamentMatch> get _allMatches => switch (tournament) {
        SeriesHolder h => h.state.matches,
        TriSeriesHolder h => [
            ...h.state.leagueMatches,
            if (h.state.finalMatch != null) h.state.finalMatch!,
          ],
        BigTournamentHolder h => [
            for (final g in h.state.phase1Groups) ...g.matches,
            if (h.state.phase2Groups != null)
              for (final g in h.state.phase2Groups!) ...g.matches,
            if (h.state.sf1 != null) h.state.sf1!,
            if (h.state.sf2 != null) h.state.sf2!,
            if (h.state.finalMatch != null) h.state.finalMatch!,
          ],
        MultiFormatSeriesHolder h => [
            for (final seg in h.state.segments) ...seg.matches,
          ],
        InternationalCupHolder h => [
            ...h.state.phase1Schedule,
            if (h.state.phase2Groups != null) ...h.state.phase2Schedule,
            if (h.state.sf1 != null) h.state.sf1!,
            if (h.state.sf2 != null) h.state.sf2!,
            if (h.state.finalMatch != null) h.state.finalMatch!,
          ],
      };

  @override
  Widget build(BuildContext context) {
    final matches = _allMatches;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: matches.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _MatchTile(match: matches[i]),
    );
  }
}

class _MatchTile extends StatefulWidget {

  final TournamentMatch match;
  const _MatchTile({required this.match});
  @override
  State<_MatchTile> createState() => __MatchTileState();
}

class __MatchTileState extends State<_MatchTile> {
  TournamentMatch get match => widget.match;


  @override
  Widget build(BuildContext context) {
    final done = match.result != null;
    final r = match.result;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: done ? Theme.of(context).colorScheme.outlineVariant : Theme.of(context).colorScheme.outline),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${match.team1Name} vs ${match.team2Name}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 2),
            Text(match.phase,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11)),
            if (done && r != null) ...[
              const SizedBox(height: 4),
              Text(r.matchResult,
                  style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
            ],
          ]),
        ),
        if (!done)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
            ),
            child: Text('In Progress',
                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 10, fontWeight: FontWeight.bold)),
          ),
        if (done && r != null)
          _miniScore(r),
      ]),
    );
  }

  Widget _miniScore(MatchState r) {
    final inn1 = r.innings1;
    final inn2 = r.innings2;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text('${r.setup.team1Name}: ${inn1.totalRuns}/${inn1.wickets}',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 11)),
      Text('${r.setup.team2Name}: ${inn2.totalRuns}/${inn2.wickets}',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 11)),
    ]);
  }
}


// ── Squad tab ─────────────────────────────────────────────────────────────────

class _TeamSquad {
  final String name;
  final List<Player> players;
  _TeamSquad(this.name, this.players);
}

class _SquadTab extends StatefulWidget {
  final List<_TeamSquad> teams;
  const _SquadTab({required this.teams});
  @override
  State<_SquadTab> createState() => _SquadTabState();
}

class _SquadTabState extends State<_SquadTab> {
  int _idx = 0;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      if (widget.teams.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(widget.teams.length, (i) {
                final sel = _idx == i;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _idx = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: sel ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: sel ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
                      ),
                      child: Text(widget.teams[i].name,
                          style: TextStyle(
                              color: sel ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
                              fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                              fontSize: 13)),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: widget.teams[_idx].players.length,
          separatorBuilder: (_, __) => Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
          itemBuilder: (_, i) {
            final p = widget.teams[_idx].players[i];
            final tags = <String>[
              if (p.isCaptain) 'C',
              if (p.isWicketKeeper) 'WK',
            ];
            final roleLabel = switch (p.role) {
              PlayerRole.batter => 'BAT',
              PlayerRole.bowler => 'BOWL',
              PlayerRole.allRounder => 'AR',
            };
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  child: Text('${i + 1}',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 11)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(p.name,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14)),
                ),
                for (final tag in tags)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: Text(tag,
                        style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(roleLabel,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 10)),
                ),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

// ── No match in progress ──────────────────────────────────────────────────────

class _NoMatchInProgress extends StatefulWidget {

  final bool isOver;
  final AnyTournament tournament;
  const _NoMatchInProgress({required this.isOver, required this.tournament});
  @override
  State<_NoMatchInProgress> createState() => __NoMatchInProgressState();
}

class __NoMatchInProgressState extends State<_NoMatchInProgress> {
  bool get isOver => widget.isOver;
  AnyTournament get tournament => widget.tournament;


  TournamentMatch? get _lastPlayed {
    final all = _StatsTab._allPlayedMatches(tournament);
    return all.isEmpty ? null : all.last;
  }

  @override
  Widget build(BuildContext context) {
    final last = _lastPlayed;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const SizedBox(height: 16),
        if (isOver)
          _banner(Icons.emoji_events, Colors.amber, 'Tournament Completed')
        else
          _banner(Icons.hourglass_empty, Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), 'Break — No match in progress'),
        if (last != null) ...[
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('LAST RESULT',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4)),
          ),
          const SizedBox(height: 8),
          _MatchTile(match: last),
        ],
        const SizedBox(height: 20),
        Text('View Points Table, Stats and Matches tabs for full details',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24), fontSize: 12),
            textAlign: TextAlign.center),
      ]),
    );
  }

  Widget _banner(IconData icon, Color color, String label) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 14, fontWeight: FontWeight.w600)),
        ]),
      );
}


// ── Stats tab ─────────────────────────────────────────────────────────────────

class _AggStats {
  final String name;
  final String team;
  int battingInnings = 0;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  int hs = 0;
  int notOuts = 0;
  int wickets = 0;
  int runsConceded = 0;
  int ballsBowled = 0;
  int maidens = 0;

  _AggStats(this.name, this.team);

  double get avg {
    final outs = battingInnings - notOuts;
    return outs == 0 ? runs.toDouble() : runs / outs;
  }

  double get sr => balls == 0 ? 0 : runs * 100 / balls;
  double get economy =>
      ballsBowled == 0 ? 0 : runsConceded * 6 / ballsBowled;
  String get oversStr => '${ballsBowled ~/ 6}.${ballsBowled % 6}';
}

class _StatsTab extends StatefulWidget {
  final AnyTournament tournament;
  const _StatsTab({required this.tournament});

  static List<TournamentMatch> _allPlayedMatches(AnyTournament t) {
    final out = <TournamentMatch>[];
    switch (t) {
      case SeriesHolder h:
        out.addAll(h.state.matches.where((m) => m.result != null));
      case TriSeriesHolder h:
        out.addAll(h.state.leagueMatches.where((m) => m.result != null));
        if (h.state.finalMatch?.result != null) out.add(h.state.finalMatch!);
      case BigTournamentHolder h:
        for (final g in h.state.phase1Groups) {
          out.addAll(g.matches.where((m) => m.result != null));
        }
        if (h.state.phase2Groups != null) {
          for (final g in h.state.phase2Groups!) {
            out.addAll(g.matches.where((m) => m.result != null));
          }
        }
        if (h.state.sf1?.result != null) out.add(h.state.sf1!);
        if (h.state.sf2?.result != null) out.add(h.state.sf2!);
        if (h.state.finalMatch?.result != null) out.add(h.state.finalMatch!);
      case MultiFormatSeriesHolder h:
        for (final seg in h.state.segments) {
          out.addAll(seg.matches.where((m) => m.result != null));
        }
      case InternationalCupHolder h:
        out.addAll(h.state.allPlayedMatches);
    }
    return out;
  }

  @override
  State<_StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<_StatsTab> {
  bool _showBatting = true;

  Map<String, _AggStats> _buildAgg() {
    final map = <String, _AggStats>{};
    for (final match in _StatsTab._allPlayedMatches(widget.tournament)) {
      final r = match.result!;
      _processPlayers(r.team1Players, r.setup.team1Name, map);
      _processPlayers(r.team2Players, r.setup.team2Name, map);
    }
    return map;
  }

  void _processPlayers(
      List<Player> players, String team, Map<String, _AggStats> map) {
    for (final p in players) {
      final key = '${p.name}|$team';
      final agg = map.putIfAbsent(key, () => _AggStats(p.name, team));
      if (p.hasPlayedInnings || p.runsScored > 0) {
        agg.battingInnings++;
        agg.runs += p.runsScored;
        agg.balls += p.ballsFaced;
        agg.fours += p.fours;
        agg.sixes += p.sixes;
        if (p.runsScored > agg.hs) agg.hs = p.runsScored;
        if (!p.isOut) agg.notOuts++;
      }
      if (p.ballsBowled > 0) {
        agg.wickets += p.wicketsTaken;
        agg.runsConceded += p.runsConceded;
        agg.ballsBowled += p.ballsBowled;
        agg.maidens += p.maidens;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final agg = _buildAgg();
    if (agg.isEmpty) {
      return Center(
        child: Text('No matches played yet',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 15)),
      );
    }

    final all = agg.values.toList();
    final batters = all
        .where((s) => s.battingInnings > 0)
        .toList()
      ..sort((a, b) => b.runs.compareTo(a.runs));
    final bowlers = all
        .where((s) => s.ballsBowled > 0)
        .toList()
      ..sort((a, b) {
        final wDiff = b.wickets.compareTo(a.wickets);
        if (wDiff != 0) return wDiff;
        return a.economy.compareTo(b.economy);
      });

    return Column(children: [
      // Toggle
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showBatting = true),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _showBatting
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(10)),
                  border: Border.all(
                      color: _showBatting
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
                ),
                child: Text('Batting',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: _showBatting ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        fontWeight: _showBatting
                            ? FontWeight.bold
                            : FontWeight.normal,
                        fontSize: 13)),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showBatting = false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !_showBatting
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(10)),
                  border: Border.all(
                      color: !_showBatting
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
                ),
                child: Text('Bowling',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: !_showBatting ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        fontWeight: !_showBatting
                            ? FontWeight.bold
                            : FontWeight.normal,
                        fontSize: 13)),
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      // Header
      _showBatting
          ? _battingHeader()
          : _bowlingHeader(),
      Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
      // Rows
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.only(bottom: 16),
          itemCount:
              _showBatting ? batters.length : bowlers.length,
          separatorBuilder: (_, __) =>
              Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
          itemBuilder: (_, i) => _showBatting
              ? _battingRow(batters[i], i + 1)
              : _bowlingRow(bowlers[i], i + 1),
        ),
      ),
    ]);
  }

  Widget _battingHeader() => Container(
        color: context.cp.tableHeader,
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(children: [
          const SizedBox(width: 22),
          Expanded(
              child: Text('BATTER',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                      fontSize: 10,
                      fontWeight: FontWeight.bold))),
          for (final h in ['Inn', 'Runs', 'HS', 'Avg', 'SR', '4s', '6s'])
            _hCell(h),
        ]),
      );

  Widget _bowlingHeader() => Container(
        color: context.cp.tableHeader,
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(children: [
          const SizedBox(width: 22),
          Expanded(
              child: Text('BOWLER',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                      fontSize: 10,
                      fontWeight: FontWeight.bold))),
          for (final h in ['Wkt', 'Ov', 'Runs', 'Econ', 'Mdn'])
            _hCell(h),
        ]),
      );

  Widget _battingRow(_AggStats s, int rank) => Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          SizedBox(
            width: 22,
            child: Text('$rank',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11)),
          ),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis),
                  Text(s.team,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10),
                      overflow: TextOverflow.ellipsis),
                ]),
          ),
          _dCell('${s.battingInnings}'),
          _dCell('${s.runs}', bold: true, color: Theme.of(context).colorScheme.primary),
          _dCell('${s.hs}'),
          _dCell(s.avg.toStringAsFixed(1)),
          _dCell(s.sr.toStringAsFixed(1)),
          _dCell('${s.fours}'),
          _dCell('${s.sixes}'),
        ]),
      );

  Widget _bowlingRow(_AggStats s, int rank) => Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          SizedBox(
            width: 22,
            child: Text('$rank',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 11)),
          ),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis),
                  Text(s.team,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38), fontSize: 10),
                      overflow: TextOverflow.ellipsis),
                ]),
          ),
          _dCell('${s.wickets}', bold: true, color: Theme.of(context).colorScheme.primary),
          _dCell(s.oversStr),
          _dCell('${s.runsConceded}'),
          _dCell(s.economy.toStringAsFixed(2)),
          _dCell('${s.maidens}'),
        ]),
      );

  Widget _hCell(String h) => SizedBox(
        width: 38,
        child: Text(h,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                fontSize: 10,
                fontWeight: FontWeight.bold)),
      );

  Widget _dCell(String v, {bool bold = false, Color? color}) =>
      SizedBox(
        width: 38,
        child: Text(v,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: bold ? (color ?? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)) : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                fontSize: 12,
                fontWeight:
                    bold ? FontWeight.bold : FontWeight.normal)),
      );
}
