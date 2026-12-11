import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, HapticFeedback;
import '../models.dart';
import '../database/app_database.dart';
import '../database/history_database.dart';
import '../services/motm_service.dart';
import '../services/live_session_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cricket_3d.dart';
import '../widgets/pulsing_dot.dart';
import '../widgets/tap_scale.dart';
import 'scorecard_screen.dart';
import 'toss_screen.dart';

/// The main live-scoring screen. Handles ball-by-ball input, undo, wickets,
/// extras, Test declaration/follow-on, Super Overs, and live broadcast.
class MatchScreen extends StatefulWidget {
  final MatchState state;
  final void Function(MatchState)? onMatchComplete;
  final bool isResuming;
  const MatchScreen({
    super.key,
    required this.state,
    this.onMatchComplete,
    this.isResuming = false,
  });
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen>
    with TickerProviderStateMixin {
  late MatchState _ms;
  MatchState get ms => _ms;

  final List<Map<String, dynamic>> _undoStack = [];
  static const _maxUndo = 30;

  String? _liveCode;
  String? _milestoneMsg;
  int? _milestoneValue;
  String _milestonePlayer = '';
  int _milestoneRuns = 0;
  int? _haulWickets;
  String _haulBowler = '';
  int _haulRuns = 0;
  String _haulOvers = '0.0';
  String _haulFormatTag = '';

  late final AnimationController _flashCtrl;
  late final Animation<double> _flashScale;
  late final Animation<double> _flashOpacity;
  late final AnimationController _shakeCtrl;
  late final AnimationController _milestoneCtrl;
  late final AnimationController _bowlerHaulCtrl;
  String _flashLabel = '';
  Color _flashColor = Colors.white;
  bool _flashBurst = false;

  @override
  void initState() {
    super.initState();
    _ms = widget.state;
    _flashCtrl = AnimationController(
      duration: const Duration(milliseconds: 1350),
      vsync: this,
    );
    _flashScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.2, end: 1.15)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 28,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 42),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.3)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 30,
      ),
    ]).animate(_flashCtrl);
    _flashOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 14),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 62),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 24),
    ]).animate(_flashCtrl);

    _shakeCtrl = AnimationController(
      duration: const Duration(milliseconds: 340),
      vsync: this,
    );
    _milestoneCtrl = AnimationController(
      duration: const Duration(milliseconds: 2200),
      vsync: this,
    );
    _bowlerHaulCtrl = AnimationController(
      duration: const Duration(milliseconds: 2300),
      vsync: this,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.isResuming) {
        _handleResumeState();
      } else {
        _showOpeningSelection();
      }
    });
  }

  @override
  void dispose() {
    _flashCtrl.dispose();
    _shakeCtrl.dispose();
    _milestoneCtrl.dispose();
    _bowlerHaulCtrl.dispose();
    super.dispose();
  }

  // ── undo & persist ────────────────────────────────────────────────────────

  void _pushUndo() {
    _undoStack.add(AppDatabase.matchStateToJson(_ms));
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
  }

  void _undoLastBall() {
    if (_undoStack.isEmpty) return;
    HapticFeedback.selectionClick();
    final snap = _undoStack.removeLast();
    setState(() {
      _ms = AppDatabase.matchStateFromJson(snap);
      _milestoneMsg = null;
      _milestoneValue = null;
      _milestoneCtrl.reset();
      _haulWickets = null;
      _bowlerHaulCtrl.reset();
    });
    _autoSave();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Reverted last action'),
          duration: Duration(milliseconds: 1200),
        ),
      );
  }

  void _autoSave() {
    if (widget.onMatchComplete == null) {
      if (!ms.matchOver) AppDatabase.saveMatch(ms);
    }
    _pushLive();
  }

  void _pushLive() {
    final code = _liveCode ?? LiveSessionService.activeTournamentCode;
    if (code == null) return;
    LiveSessionService.pushLiveTick(code, ms);
    if (_liveCode != null) {
      LiveSessionService.pushStandaloneMatch(code, ms);
    } else {
      LiveSessionService.pushTournamentCurrentMatch(code, ms);
    }
  }

  Future<void> _goLive() async {
    if (_liveCode != null) {
      _showLiveCodeDialog(_liveCode!);
      return;
    }
    final code = await LiveSessionService.createMatchSession(ms);
    if (!mounted) return;
    setState(() => _liveCode = code);
    _showLiveCodeDialog(code);
  }

  void _showLiveCodeDialog(String code) {
    final cs = context.cs;
    final cp = context.cp;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Live Code',
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.bold)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Share this code with viewers:',
              style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.6), fontSize: 13)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            decoration: BoxDecoration(
              color: cp.accentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cp.accent, width: 1.8),
            ),
            child: Text(
              code,
              style: TextStyle(
                color: cp.accent,
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Viewers open the app → Watch Live → enter this code',
            style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.45), fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Code copied!')));
              }
            },
            child: Text('Copy', style: TextStyle(color: cp.accent)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              LiveSessionService.endSession(code);
              if (mounted) setState(() => _liveCode = null);
            },
            child:
                Text('Stop Live', style: TextStyle(color: cp.wicket)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
          ),
        ],
      ),
    );
  }

  void _clearSave() {
    if (widget.onMatchComplete == null) AppDatabase.clearMatch();
  }

  void _handleResumeState() {
    if (ms.matchOver) {
      _showMatchOver();
      return;
    }
    if (ms.currentInningsObj.isComplete) {
      _endInnings();
      return;
    }
  }

  void _showFlash(String label, Color color, {bool burst = false}) {
    setState(() {
      _flashLabel = label;
      _flashColor = color;
      _flashBurst = burst;
    });
    _flashCtrl.forward(from: 0.0);
  }

  void _showMilestone(
    String msg, {
    required int milestone,
    required String playerName,
    required int runs,
  }) {
    setState(() {
      _milestoneMsg = msg;
      _milestoneValue = milestone;
      _milestonePlayer = playerName;
      _milestoneRuns = runs;
    });
    _milestoneCtrl.forward(from: 0.0).then((_) {
      if (mounted && _milestoneMsg == msg) {
        setState(() => _milestoneValue = null);
      }
    });
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (mounted && _milestoneMsg == msg) {
        setState(() => _milestoneMsg = null);
      }
    });
  }

  int? get _bowlerHaulTarget => switch (ms.setup.format) {
        MatchFormat.t20 => 3,
        MatchFormat.odi => 4,
        MatchFormat.test => 5,
        _ => null,
      };

  String get _formatHaulTag => switch (ms.setup.format) {
        MatchFormat.t20 => 'T20',
        MatchFormat.odi => 'ODI',
        MatchFormat.test => 'TEST',
        _ => '',
      };

  bool _triggerBowlerHaulIfReached(Player bowler, int prevWickets) {
    final target = _bowlerHaulTarget;
    if (target == null) return false;
    if (prevWickets < target && bowler.wicketsTaken >= target) {
      final msg =
          '$target-Wicket Haul! ${bowler.wicketsTaken}/${bowler.runsConceded} for ${bowler.name}';
      _showBowlerHaul(
        msg,
        wickets: bowler.wicketsTaken,
        bowlerName: bowler.name,
        runsConceded: bowler.runsConceded,
        overs: bowler.setsString(_setSize),
        formatTag: _formatHaulTag,
      );
      return true;
    }
    return false;
  }

  void _showBowlerHaul(
    String msg, {
    required int wickets,
    required String bowlerName,
    required int runsConceded,
    required String overs,
    required String formatTag,
  }) {
    setState(() {
      _milestoneMsg = msg;
      _haulWickets = wickets;
      _haulBowler = bowlerName;
      _haulRuns = runsConceded;
      _haulOvers = overs;
      _haulFormatTag = formatTag;
    });
    _bowlerHaulCtrl.forward(from: 0.0).then((_) {
      if (mounted && _milestoneMsg == msg) {
        setState(() => _haulWickets = null);
      }
    });
    Future.delayed(const Duration(milliseconds: 2700), () {
      if (mounted && _milestoneMsg == msg) {
        setState(() => _milestoneMsg = null);
      }
    });
  }

  Widget _buildFlash() {
    final cp = context.cp;
    final t = _flashCtrl.value;
    final isSix = _flashLabel == '6';
    final isFour = _flashLabel == '4';
    final isNumeric = isSix || isFour;
    final isOut = _flashLabel == 'OUT!';
    final fontSize = isNumeric ? 84.0 : isOut ? 52.0 : 38.0;
    final tiltY = sin(t * pi) * 0.28 * (isFour ? -1.0 : 1.0);
    final tiltX = (1.0 - t).clamp(0.0, 1.0) * -0.22;

    return SizedBox(
      width: 320,
      height: 270,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (_flashBurst && isNumeric)
            CustomPaint(
              size: const Size(320, 270),
              painter: Confetti3DPainter(
                progress: t,
                colors: isSix
                    ? [cp.gold, cp.six, Colors.white, cp.accent]
                    : [cp.four, Colors.lightBlueAccent, Colors.white],
                seed: isSix ? 66 : 44,
                count: isSix ? 36 : 24,
              ),
            ),
          if (_flashBurst)
            CustomPaint(
              size: const Size(320, 270),
              painter: _FlashBurstPainter(
                progress: t,
                color: _flashColor,
              ),
            ),
          if (isOut)
            Positioned(
              top: 6,
              child: CustomPaint(
                size: const Size(290, 185),
                painter: WicketStumps3DPainter(
                  progress: t,
                  accent: _flashColor,
                  gold: cp.gold,
                ),
              ),
            ),
          Positioned(
            bottom: isOut ? 14 : null,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0020)
                ..rotateY(tiltY)
                ..rotateX(tiltX),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isNumeric ? 34.0 : 24.0,
                  vertical: isNumeric ? 14.0 : 11.0,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(_flashColor, Colors.white, 0.16)!,
                      _flashColor.withValues(alpha: 0.95),
                      Color.lerp(_flashColor, Colors.black, 0.24)!,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _flashColor.withValues(alpha: 0.55),
                      blurRadius: 42,
                      spreadRadius: 10,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _flashLabel,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                        letterSpacing: isNumeric ? -2.0 : 0.8,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(2, 3),
                          ),
                        ],
                      ),
                    ),
                    if (isNumeric) ...[
                      const SizedBox(height: 2),
                      Text(
                        isSix ? 'MAXIMUM!' : 'BOUNDARY!',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3.0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // 3D spinning cricket ball flying across screen on boundaries
          if (isNumeric)
            Positioned(
              left: isSix
                  ? 26 + Curves.easeOutCubic.transform(t) * 210
                  : 18 + Curves.easeOut.transform(t) * 230,
              top: isSix
                  ? 180 - sin(t * pi) * 145
                  : 155 - sin(t * pi) * 58,
              child: CricketBall3D(
                size: isSix ? (24.0 + t * 38.0) : (26.0 + t * 14.0),
                yaw: t * 10.5,
                pitch: t * 6.5,
                roll: t * 3.0,
                glowColor: _flashColor.withValues(alpha: 0.45),
              ),
            ),
        ],
      ),
    );
  }

  // ── helpers ───────────────────────────────────────────────────────────────

  bool get _isHundred => ms.setup.isHundred;
  bool get _isTest => ms.setup.isTest;
  int get _setSize => ms.setup.setSize;
  int get _maxWickets => ms.setup.maxWickets;

  int get _maxSetsPerBowler {
    if (_isTest) return 9999;
    final ov = ms.setup.effectiveOvers;
    return (ov / 5).floor().clamp(1, ov);
  }

  bool _canBowl(Player p) =>
      p.role == PlayerRole.bowler || p.role == PlayerRole.allRounder;

  bool _quotaReached(Player p) =>
      (p.ballsBowled ~/ _setSize) >= _maxSetsPerBowler;

  String _bowlerSetsDisplay(Player p) => p.setsString(_setSize);

  Widget _bowlerTypeBadge(Player p) {
    final label = p.bowlerType == BowlerType.fast
        ? 'Fast'
        : p.bowlerType == BowlerType.spin
            ? 'Spin'
            : '';
    if (label.isEmpty) return const SizedBox.shrink();
    final color =
        p.bowlerType == BowlerType.fast ? Colors.deepOrange : Colors.indigo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      child: Text(
        label,
        style: const TextStyle(
            color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  void _swapStrikeManual() {
    if (ms.matchOver) return;
    _pushUndo();
    HapticFeedback.selectionClick();
    setState(() => _swapEnds(ms.currentInningsObj));
    _autoSave();
  }

  // ── core scoring ──────────────────────────────────────────────────────────

  void _addRuns(
    int runs, {
    bool wide = false,
    bool noBall = false,
    bool bye = false,
    bool legBye = false,
  }) {
    _pushUndo();
    bool setEnded = false;
    final cp = context.cp;
    final inn = ms.currentInningsObj;
    final prevStrikerRuns = inn.striker.runsScored;
    final prevStrikerName = inn.striker.name;

    setState(() {
      final bowler = inn.currentBowler;
      final striker = inn.striker;

      if (wide) {
        inn.wides += 1 + runs;
        inn.totalRuns += 1 + runs;
        bowler.runsConceded += 1 + runs;
        bowler.widesBowled += 1 + runs;
        inn.ballLog.add('WD${runs > 0 ? "+$runs" : ""}');
        if (runs % 2 != 0) _swapEnds(inn);
        _checkWinCondition();
        return;
      }

      if (noBall) {
        inn.noBalls++;
        inn.totalRuns += 1 + runs;
        bowler.noBallsBowled++;
        bowler.runsConceded++; // 1 NB penalty always charged to bowler

        striker.ballsFaced++;
        if (!bye && !legBye) {
          striker.runsScored += runs;
          bowler.runsConceded += runs;
          if (runs == 4) striker.fours++;
          if (runs == 6) striker.sixes++;
          inn.ballLog.add('NB${runs > 0 ? "+$runs" : ""}');
        } else {
          if (bye) {
            inn.byes += runs;
            inn.ballLog.add('NB+B$runs');
          } else {
            inn.legByes += runs;
            inn.ballLog.add('NB+LB$runs');
          }
        }
        if (runs % 2 != 0) _swapEnds(inn);
        _checkWinCondition();
        return;
      }

      // Legal ball
      inn.balls++;
      striker.ballsFaced++;

      if (bye || legBye) {
        // Byes and leg-byes add to team total only, NEVER bowler runs conceded.
        if (bye) {
          inn.byes += runs;
        } else {
          inn.legByes += runs;
        }
        inn.totalRuns += runs;
        inn.ballLog.add(bye ? 'B$runs' : 'LB$runs');
      } else {
        striker.runsScored += runs;
        if (runs == 4) striker.fours++;
        if (runs == 6) striker.sixes++;
        inn.totalRuns += runs;
        bowler.runsConceded += runs;
        inn.ballLog.add('$runs');
      }

      bowler.ballsBowled++;
      if (runs % 2 != 0) _swapEnds(inn);

      if (_checkWinCondition()) return;
      if (_isInningsOver()) return;

      if (inn.balls % _setSize == 0) {
        final swapEnds = _isHundred ? (inn.balls % 10 == 0) : true;
        _finalizeSet(swapEnds: swapEnds);
        setEnded = true;
      }
    });

    _autoSave();

    // Check batter milestone (50 / 100)
    int? hitMilestone;
    if (!wide && !bye && !legBye) {
      final newRuns = prevStrikerRuns + runs;
      if (prevStrikerRuns < 100 && newRuns >= 100) {
        hitMilestone = 100;
        _showMilestone(
          'Century! 100 for $prevStrikerName',
          milestone: 100,
          playerName: prevStrikerName,
          runs: newRuns,
        );
      } else if (prevStrikerRuns < 50 && newRuns >= 50) {
        hitMilestone = 50;
        _showMilestone(
          'Half-Century! 50 for $prevStrikerName',
          milestone: 50,
          playerName: prevStrikerName,
          runs: newRuns,
        );
      }
    }

    if (setEnded) _showChangeBowler();

    if (hitMilestone != null) {
      HapticFeedback.heavyImpact();
    } else if (!wide && !bye && !legBye && runs == 6) {
      HapticFeedback.heavyImpact();
      _showFlash('6', cp.six, burst: true);
    } else if (!wide && !bye && !legBye && runs == 4) {
      HapticFeedback.mediumImpact();
      _showFlash('4', cp.four, burst: true);
    } else if (wide) {
      HapticFeedback.lightImpact();
      _showFlash('Wide', cp.wide);
    } else if (noBall && runs == 0) {
      HapticFeedback.lightImpact();
      _showFlash('No Ball', cp.noBall);
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _swapEnds(Innings inn) {
    final tmp = inn.strikerIndex;
    inn.strikerIndex = inn.nonStrikerIndex;
    inn.nonStrikerIndex = tmp;
  }

  void _finalizeSet({bool swapEnds = true}) {
    final inn = ms.currentInningsObj;
    if (inn.currentBowler.checkMaiden()) inn.currentBowler.maidens++;
    inn.overHistory.add(List.from(inn.ballLog));
    inn.ballLog.clear();
    if (swapEnds) _swapEnds(inn);
  }

  bool _isInningsOver() {
    final inn = ms.currentInningsObj;
    final allOut = inn.wickets >= _maxWickets;
    final ballsUp = !_isTest && inn.balls >= ms.setup.ballsPerInnings;
    if (allOut || ballsUp) {
      if (!allOut) inn.saveCurrentPartnership();
      inn.isComplete = true;
      _endInnings();
      return true;
    }
    return false;
  }

  bool _checkWinCondition() {
    if (!_isTest && ms.currentInnings == 2) {
      final inn = ms.currentInningsObj;
      if (inn.totalRuns >= ms.target) {
        inn.saveCurrentPartnership();
        inn.isComplete = true;
        final wl = _maxWickets - inn.wickets;
        ms.matchResult =
            '${ms.battingTeamName} won by $wl wicket${wl != 1 ? "s" : ""}';
        ms.winnerName = ms.battingTeamName;
        ms.matchOver = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showMatchOver());
        return true;
      }
    }
    if (_isTest && ms.currentInnings == 4) {
      final inn = ms.currentInningsObj;
      if (inn.totalRuns >= ms.target) {
        inn.saveCurrentPartnership();
        inn.isComplete = true;
        final wl = 10 - inn.wickets;
        ms.matchResult =
            '${ms.battingTeamName} won by $wl wicket${wl != 1 ? "s" : ""}';
        ms.winnerName = ms.battingTeamName;
        ms.matchOver = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showMatchOver());
        return true;
      }
    }
    return false;
  }

  void _endInnings() {
    final inn = ms.currentInningsObj;
    if (inn.ballLog.isNotEmpty) {
      inn.overHistory.add(List.from(inn.ballLog));
      inn.ballLog.clear();
    }

    if (_isTest) {
      _endTestInnings();
      return;
    }

    if (ms.currentInnings == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showInningsBreak());
    } else {
      if (!ms.matchOver) {
        final inn2 = ms.innings2;
        final deficit = ms.target - 1 - inn2.totalRuns;
        if (deficit > 0) {
          ms.matchResult =
              '${ms.bowlingTeamName} won by $deficit run${deficit != 1 ? "s" : ""}';
          ms.winnerName = ms.bowlingTeamName;
          ms.matchOver = true;
        } else {
          if (ms.setup.isSuperOver) {
            ms.matchResult = 'Tied';
            ms.winnerName = '';
            ms.matchOver = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _clearSave();
              widget.onMatchComplete?.call(ms);
              if (mounted) Navigator.pop(context);
            });
            return;
          } else if (!ms.setup.isTest) {
            WidgetsBinding.instance
                .addPostFrameCallback((_) => _startSuperOver(1));
            return;
          } else {
            ms.matchResult = 'Match Tied';
            ms.winnerName = '';
            ms.matchOver = true;
          }
        }
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _showMatchOver());
    }
  }

  void _endTestInnings() {
    switch (ms.currentInnings) {
      case 1:
      case 2:
        WidgetsBinding.instance.addPostFrameCallback((_) => _showTestBreak());
      case 3:
        final bat3IsT1 = ms.isTeam1BattingIn(3);
        final bat3Total = ms.runsForTeam(bat3IsT1);
        final otherTotal = ms.runsForTeam(!bat3IsT1);
        if (bat3Total < otherTotal) {
          final diff = otherTotal - bat3Total;
          final winner = ms.bowlingTeamIn(3);
          ms.matchResult =
              '$winner won by an innings and $diff run${diff != 1 ? "s" : ""}';
          ms.winnerName = winner;
          ms.matchOver = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _showMatchOver());
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) => _showTestBreak());
        }
      case 4:
        if (!ms.matchOver) {
          final t1Total = ms.runsForTeam(true);
          final t2Total = ms.runsForTeam(false);
          if (t1Total == t2Total) {
            ms.matchResult = 'Match Tied';
            ms.winnerName = '';
          } else if (t1Total > t2Total) {
            final diff = t1Total - t2Total;
            ms.matchResult =
                '${ms.setup.team1Name} won by $diff run${diff != 1 ? "s" : ""}';
            ms.winnerName = ms.setup.team1Name;
          } else {
            final diff = t2Total - t1Total;
            ms.matchResult =
                '${ms.setup.team2Name} won by $diff run${diff != 1 ? "s" : ""}';
            ms.winnerName = ms.setup.team2Name;
          }
          ms.matchOver = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _showMatchOver());
        }
    }
  }

  void _declareInnings() {
    if (!_isTest || ms.matchOver) return;
    final cs = context.cs;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Declare Innings?',
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.bold)),
        content: Text(
          '${ms.battingTeamName} will declare at ${ms.currentInningsObj.totalRuns}/${ms.currentInningsObj.wickets}.',
          style: TextStyle(color: cs.onSurface.withValues(alpha: 0.75)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _pushUndo();
              setState(() {
                final inn = ms.currentInningsObj;
                inn.saveCurrentPartnership();
                inn.declared = true;
                inn.isComplete = true;
              });
              _endInnings();
              _autoSave();
            },
            child: const Text('Declare'),
          ),
        ],
      ),
    );
  }

  void _drawTestMatch() {
    if (!_isTest || ms.matchOver) return;
    final cs = context.cs;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('End Match as Draw?',
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.bold)),
        content: Text(
          'Time expired or captains agreed to draw the Test match.',
          style: TextStyle(color: cs.onSurface.withValues(alpha: 0.75)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                ms.currentInningsObj.saveCurrentPartnership();
                ms.currentInningsObj.isComplete = true;
                ms.matchResult = 'Match Drawn';
                ms.winnerName = '';
                ms.matchOver = true;
              });
              _showMatchOver();
            },
            child: const Text('End as Draw'),
          ),
        ],
      ),
    );
  }

  // ── dialogs ───────────────────────────────────────────────────────────────

  Widget _radioCircle(bool selected, Color color) {
    final cs = context.cs;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? color : cs.onSurface.withValues(alpha: 0.35),
          width: 2,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            )
          : null,
    );
  }

  void _showChangeBowler() {
    final inn = ms.currentInningsObj;
    final justBowledIdx = inn.currentBowlerIndex;
    final lockJustBowled = !_isHundred;
    final isEndChange = _isHundred && inn.balls % 10 == 0;

    final eligible = inn.bowlingTeamPlayers
        .asMap()
        .entries
        .where((e) => _canBowl(e.value))
        .toList();

    final quotaRelaxed = eligible
        .where((e) => !(lockJustBowled && e.key == justBowledIdx))
        .every((e) => _quotaReached(e.value));

    final quotaLabel = _isTest
        ? 'No limit'
        : _isHundred
            ? 'Max 20 balls'
            : 'Max $_maxSetsPerBowler ov';

    final dialogTitle = isEndChange
        ? 'End Changed — Select Next Bowler'
        : _isHundred
            ? 'Select Next Bowler (5 balls)'
            : 'Select Next Bowler';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        int? selected = _isHundred ? justBowledIdx : null;
        return StatefulBuilder(builder: (ctx, setSt) {
          final cs = Theme.of(ctx).colorScheme;
          final cp = context.cp;
          return AlertDialog(
            title: Text(dialogTitle,
                style: TextStyle(
                    color: cs.onSurface, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isEndChange)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: cp.four.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: cp.four.withValues(alpha: 0.4)),
                      ),
                      child: Row(children: [
                        Icon(Icons.swap_horiz, color: cp.four, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Ends changed — batting from opposite end',
                            style: TextStyle(color: cp.four, fontSize: 12),
                          ),
                        ),
                      ]),
                    ),
                  Row(children: [
                    Expanded(
                      child: Text(
                        _isHundred
                            ? 'Same bowler can continue or pick another:'
                            : 'Choose the bowler for the next over:',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7),
                            fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: cp.goldSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        quotaLabel,
                        style: TextStyle(
                          color: cp.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (eligible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('No eligible bowlers.',
                          style: TextStyle(color: cp.wicket)),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: eligible.map((e) {
                            final i = e.key;
                            final p = e.value;
                            final isJustBowled =
                                lockJustBowled && i == justBowledIdx;
                            final hitQuota = !quotaRelaxed && _quotaReached(p);
                            final disabled = isJustBowled || hitQuota;
                            final isContinue = _isHundred && i == justBowledIdx;
                            return ListTile(
                              enabled: !disabled,
                              onTap: disabled
                                  ? null
                                  : () => setSt(() => selected = i),
                              leading: _radioCircle(
                                selected == i,
                                disabled
                                    ? cs.onSurface.withValues(alpha: 0.25)
                                    : cp.accent,
                              ),
                              title: Row(children: [
                                Flexible(
                                  child: Text(
                                    p.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: disabled
                                          ? cs.onSurface.withValues(alpha: 0.3)
                                          : cs.onSurface,
                                      decoration: disabled
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _bowlerTypeBadge(p),
                                if (isContinue && !hitQuota) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: cp.accentSoft,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Cont.',
                                      style: TextStyle(
                                        color: cp.accent,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                                if (hitQuota) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: cp.wicket.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Full',
                                      style: TextStyle(
                                        color: cp.wicket,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ]),
                              subtitle: Text(
                                _isHundred
                                    ? '${p.ballsBowled} / 20 balls  ${p.runsConceded}R  ${p.wicketsTaken}W'
                                    : '${_bowlerSetsDisplay(p)} / $_maxSetsPerBowler ov  ${p.runsConceded}R  ${p.wicketsTaken}W',
                                style: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.54),
                                  fontSize: 12,
                                  fontFeatures: kTabularNumbers,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              ElevatedButton(
                onPressed: selected == null
                    ? null
                    : () {
                        setState(() {
                          inn.currentBowlerIndex = selected!;
                          inn.currentBowler.startNewOver();
                          if (inn.currentBowler.bowlingPosition == 0) {
                            inn.currentBowler.bowlingPosition = inn
                                    .bowlingTeamPlayers
                                    .where((p) => p.bowlingPosition > 0)
                                    .length +
                                1;
                          }
                        });
                        Navigator.pop(ctx);
                        _autoSave();
                      },
                child: const Text('Confirm'),
              ),
            ],
          );
        });
      },
    );
  }

  void _showWicketDialog() {
    final inn = ms.currentInningsObj;
    String dismissal = 'Bowled';
    bool outIsStriker = true;
    bool crossedEnds = false;
    int? nextBatsman;
    int? fielderIndex;
    int runsCompleted = 0;

    const dismissals = [
      'Bowled',
      'Caught',
      'LBW',
      'Run Out',
      'Stumped',
      'Hit Wicket',
      'Retired Hurt',
      'Retired Out',
      'Obstructing',
    ];

    final unusedCount = inn.battingTeamPlayers.asMap().entries.where((e) {
      final p = e.value;
      return !p.isOut &&
          !p.hasPlayedInnings &&
          e.key != inn.strikerIndex &&
          e.key != inn.nonStrikerIndex;
    }).length;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(builder: (ctx, setSt) {
        final cs = Theme.of(ctx).colorScheme;
        final cp = context.cp;
        final isRetiredHurt = dismissal == 'Retired Hurt';
        final canChooseBatter =
            dismissal == 'Run Out' || dismissal == 'Retired Hurt' || dismissal == 'Retired Out';
        final needsNextBatter =
            isRetiredHurt ? unusedCount > 0 : (inn.wickets + 1 < _maxWickets && unusedCount > 0);
        final canConfirm = !needsNextBatter || nextBatsman != null;

        return AlertDialog(
          title: Text('Wicket!',
              style: TextStyle(
                  color: cp.wicket,
                  fontWeight: FontWeight.bold,
                  fontSize: 22)),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dismissal type:',
                    style:
                        TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: dismissals.map((d) {
                      final sel = dismissal == d;
                      return ChoiceChip(
                        label: Text(d),
                        selected: sel,
                        onSelected: (_) => setSt(() {
                          dismissal = d;
                          runsCompleted = 0;
                          crossedEnds = false;
                          if (d != 'Run Out' &&
                              d != 'Retired Hurt' &&
                              d != 'Retired Out') {
                            outIsStriker = true;
                          }
                        }),
                        selectedColor: cp.wicket,
                        labelStyle: TextStyle(
                          color: sel
                              ? Colors.white
                              : cs.onSurface.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      );
                    }).toList(),
                  ),
                  if (canChooseBatter) ...[
                    const SizedBox(height: 14),
                    Text('Who is out / retiring?',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7))),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Text(inn.striker.name,
                              overflow: TextOverflow.ellipsis),
                          selected: outIsStriker,
                          onSelected: (_) =>
                              setSt(() => outIsStriker = true),
                          selectedColor: cp.wicket,
                          labelStyle: TextStyle(
                            color: outIsStriker ? Colors.white : cs.onSurface,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Text(inn.nonStriker.name,
                              overflow: TextOverflow.ellipsis),
                          selected: !outIsStriker,
                          onSelected: (_) =>
                              setSt(() => outIsStriker = false),
                          selectedColor: cp.wicket,
                          labelStyle: TextStyle(
                            color: !outIsStriker ? Colors.white : cs.onSurface,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ]),
                  ],
                  if (dismissal == 'Run Out') ...[
                    const SizedBox(height: 14),
                    Text('Runs completed before dismissal:',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7))),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [0, 1, 2, 3, 4].map((r) {
                        final sel = runsCompleted == r;
                        return GestureDetector(
                          onTap: () => setSt(() => runsCompleted = r),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: sel ? cp.wide : cs.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: sel ? cp.wide : cs.outlineVariant),
                            ),
                            child: Text('$r',
                                style: TextStyle(
                                    color: sel
                                        ? Colors.white
                                        : cs.onSurface.withValues(alpha: 0.7),
                                    fontWeight: sel
                                        ? FontWeight.bold
                                        : FontWeight.normal)),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Batters crossed ends',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.8),
                              fontSize: 13)),
                      value: crossedEnds,
                      onChanged: (v) => setSt(() => crossedEnds = v),
                    ),
                  ],
                  if (dismissal == 'Caught' ||
                      dismissal == 'Run Out' ||
                      dismissal == 'Stumped') ...[
                    const SizedBox(height: 12),
                    Text('Fielder:',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7))),
                    const SizedBox(height: 6),
                    DropdownButton<int>(
                      dropdownColor: cs.surface,
                      hint: Text('Select fielder',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.54))),
                      value: fielderIndex,
                      isExpanded: true,
                      items: List.generate(
                        inn.bowlingTeamPlayers.length,
                        (i) => DropdownMenuItem(
                          value: i,
                          child: Text(inn.bowlingTeamPlayers[i].name,
                              style: TextStyle(color: cs.onSurface)),
                        ),
                      ),
                      onChanged: (v) => setSt(() => fielderIndex = v),
                    ),
                  ],
                  if (needsNextBatter) ...[
                    const SizedBox(height: 14),
                    Text('Next Batsman:',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7))),
                    const SizedBox(height: 6),
                    DropdownButton<int>(
                      dropdownColor: cs.surface,
                      hint: Text('Select next batsman',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.54))),
                      value: nextBatsman,
                      isExpanded: true,
                      items: List.generate(inn.battingTeamPlayers.length, (i) {
                        final p = inn.battingTeamPlayers[i];
                        if (p.isOut || p.hasPlayedInnings) return null;
                        if (i == inn.strikerIndex ||
                            i == inn.nonStrikerIndex) {
                          return null;
                        }
                        return DropdownMenuItem(
                          value: i,
                          child: Text('${i + 1}. ${p.name}',
                              style: TextStyle(color: cs.onSurface)),
                        );
                      }).whereType<DropdownMenuItem<int>>().toList(),
                      onChanged: (v) => setSt(() => nextBatsman = v),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
            ),
            ElevatedButton(
              onPressed: !canConfirm
                  ? null
                  : () {
                      _pushUndo();
                      bool setEnded = false;
                      final wicketBowler = inn.currentBowler;
                      final prevBowlerWickets = wicketBowler.wicketsTaken;
                      setState(() {
                        final bowler = inn.currentBowler;
                        final striker = inn.striker;
                        final outIdx = outIsStriker
                            ? inn.strikerIndex
                            : inn.nonStrikerIndex;
                        final partnerIdx = outIsStriker
                            ? inn.nonStrikerIndex
                            : inn.strikerIndex;
                        final outPlayer = inn.battingTeamPlayers[outIdx];

                        if (dismissal == 'Run Out' && runsCompleted > 0) {
                          striker.runsScored += runsCompleted;
                          inn.totalRuns += runsCompleted;
                          bowler.runsConceded += runsCompleted;
                        }

                        if (!isRetiredHurt) {
                          inn.balls++;
                          striker.ballsFaced++;
                          bowler.ballsBowled++;
                        }

                        final fielderName = fielderIndex != null
                            ? inn.bowlingTeamPlayers[fielderIndex!].name
                            : '';

                        if (isRetiredHurt) {
                          outPlayer.isOut = false;
                          outPlayer.dismissalInfo = 'retired hurt';
                          inn.savePartnership(
                            outIdx: outIdx,
                            partnerIdx: partnerIdx,
                          );
                          inn.ballLog.add('RH');
                          if (nextBatsman != null) {
                            if (outIsStriker) {
                              inn.strikerIndex = nextBatsman!;
                            } else {
                              inn.nonStrikerIndex = nextBatsman!;
                            }
                            inn.battingTeamPlayers[nextBatsman!]
                                .hasPlayedInnings = true;
                            inn.battingTeamPlayers[nextBatsman!]
                                .battingPosition = inn.battingTeamPlayers
                                    .where((p) => p.battingPosition > 0)
                                    .length +
                                1;
                            inn.startPartnership();
                          } else {
                            inn.isComplete = true;
                            _endInnings();
                          }
                        } else {
                          if (dismissal != 'Run Out' &&
                              dismissal != 'Retired Out' &&
                              dismissal != 'Obstructing') {
                            bowler.wicketsTaken++;
                          }
                          var info = dismissal;
                          if (fielderName.isNotEmpty) {
                            info += dismissal == 'Caught'
                                ? ' c $fielderName b ${bowler.name}'
                                : dismissal == 'Stumped'
                                    ? ' st $fielderName b ${bowler.name}'
                                    : ' ($fielderName)';
                          } else if (dismissal == 'Bowled') {
                            info = 'b ${bowler.name}';
                          } else if (dismissal == 'LBW') {
                            info = 'lbw b ${bowler.name}';
                          } else if (dismissal == 'Hit Wicket') {
                            info = 'hit wicket b ${bowler.name}';
                          }
                          outPlayer.dismissalInfo = info;
                          outPlayer.isOut = true;
                          inn.wickets++;

                          inn.fallOfWickets.add(FallOfWicket(
                            wicketNumber: inn.wickets,
                            score: inn.totalRuns,
                            balls: inn.balls,
                            batsmanName: outPlayer.name,
                          ));

                          inn.savePartnership(
                            outIdx: outIdx,
                            partnerIdx: partnerIdx,
                          );

                          inn.ballLog
                              .add(runsCompleted > 0 ? '$runsCompleted+W' : 'W');

                          if (inn.wickets < _maxWickets &&
                              nextBatsman != null) {
                            if (dismissal == 'Run Out') {
                              if (outIsStriker) {
                                if (crossedEnds) {
                                  inn.strikerIndex = partnerIdx;
                                  inn.nonStrikerIndex = nextBatsman!;
                                } else {
                                  inn.strikerIndex = nextBatsman!;
                                }
                              } else {
                                if (crossedEnds) {
                                  inn.nonStrikerIndex = partnerIdx;
                                  inn.strikerIndex = nextBatsman!;
                                } else {
                                  inn.nonStrikerIndex = nextBatsman!;
                                }
                              }
                            } else {
                              // MCC 2022 Law 18.11: new batter always takes strike on Caught/Bowled/etc.
                              if (outIsStriker) {
                                inn.strikerIndex = nextBatsman!;
                              } else {
                                inn.nonStrikerIndex = nextBatsman!;
                              }
                            }
                            inn.battingTeamPlayers[nextBatsman!]
                                .hasPlayedInnings = true;
                            inn.battingTeamPlayers[nextBatsman!]
                                .battingPosition = inn.battingTeamPlayers
                                    .where((p) => p.battingPosition > 0)
                                    .length +
                                1;
                            inn.startPartnership();
                          }

                          if (!_checkWinCondition() &&
                              !_isInningsOver() &&
                              inn.balls % _setSize == 0) {
                            final swapEnds =
                                _isHundred ? (inn.balls % 10 == 0) : true;
                            _finalizeSet(swapEnds: swapEnds);
                            setEnded = true;
                          }
                        }
                      });
                      Navigator.pop(ctx);
                      _autoSave();
                      if (setEnded) _showChangeBowler();
                      if (!isRetiredHurt) {
                        HapticFeedback.heavyImpact();
                        _shakeCtrl.forward(from: 0.0);
                        if (!_triggerBowlerHaulIfReached(
                            wicketBowler, prevBowlerWickets)) {
                          _showFlash('OUT!', cp.wicket, burst: true);
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: cp.wicket,
                foregroundColor: Colors.white,
              ),
              child: Text(isRetiredHurt ? 'Retire Batter' : 'Confirm Wicket'),
            ),
          ],
        );
      }),
    );
  }

  void _showInningsBreak() {
    final cs = context.cs;
    final cp = context.cp;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('Innings Break',
            style: TextStyle(
                color: cp.gold, fontWeight: FontWeight.bold, fontSize: 22)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            _scoreText(ms.innings1),
            style: TextStyle(color: cs.onSurface, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            '${ms.bowlingTeamName} needs ${ms.innings1.totalRuns + 1} runs to win'
            '${_isTest ? "" : " in ${ms.setup.effectiveOvers} ${_isHundred ? "sets" : "overs"}"}',
            style: TextStyle(
                color: cp.accent, fontSize: 15, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
        ]),
        actions: [
          ElevatedButton(
            onPressed: () {
              setState(() {
                ms.currentInnings = 2;
                ms.startInnings();
              });
              Navigator.pop(context);
              _showOpeningSelection();
            },
            child: const Text('Start 2nd Innings'),
          ),
        ],
      ),
    );
  }

  void _showTestBreak() {
    final cs = context.cs;
    final cp = context.cp;
    final inn = ms.currentInnings;
    final String title, body;
    final teamA = ms.team1BatsFirst ? ms.setup.team1Name : ms.setup.team2Name;
    final teamB = ms.team1BatsFirst ? ms.setup.team2Name : ms.setup.team1Name;
    final canFollowOn = ms.canEnforceFollowOn;

    if (inn == 1) {
      title = 'End of 1st Innings';
      body =
          '$teamA scored ${ms.innings1.totalRuns}/${ms.innings1.wickets}.\n$teamB now bats.';
    } else if (inn == 2) {
      final lead = ms.innings1.totalRuns - ms.innings2.totalRuns;
      title = 'End of 2nd Innings';
      if (canFollowOn) {
        body =
            '$teamA leads by $lead runs (≥ ${ms.setup.followOnThreshold}).\n$teamA can enforce the follow-on.';
      } else {
        body = lead > 0
            ? '$teamA leads by $lead runs.\n$teamA bats again.'
            : lead < 0
                ? '$teamB leads by ${-lead} runs.\n$teamA bats again.'
                : 'Scores level. $teamA bats again.';
      }
    } else {
      final bat4 = ms.battingTeamIn(4);
      final lead = ms.target - 1;
      title = 'End of 3rd Innings';
      body = '$bat4 needs ${lead + 1} runs to win.';
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(title,
            style: TextStyle(
                color: cp.gold, fontWeight: FontWeight.bold, fontSize: 20)),
        content: Text(body,
            style: TextStyle(color: cs.onSurface, fontSize: 15),
            textAlign: TextAlign.center),
        actions: [
          if (inn == 2 && canFollowOn) ...[
            OutlinedButton(
              onPressed: () {
                setState(() {
                  ms.followOnEnforced = true;
                  ms.currentInnings = 3;
                  ms.startInnings();
                });
                Navigator.pop(context);
                _showOpeningSelection();
              },
              child: Text('Enforce Follow-On ($teamB)'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  ms.followOnEnforced = false;
                  ms.currentInnings = 3;
                  ms.startInnings();
                });
                Navigator.pop(context);
                _showOpeningSelection();
              },
              child: Text('$teamA Bats Again'),
            ),
          ] else
            ElevatedButton(
              onPressed: () {
                setState(() {
                  ms.currentInnings++;
                  ms.startInnings();
                });
                Navigator.pop(context);
                _showOpeningSelection();
              },
              child: Text('Start ${inn + 1}${inn == 1 ? "nd" : inn == 2 ? "rd" : "th"} Innings'),
            ),
        ],
      ),
    );
  }

  String _scoreText(Innings inn) {
    if (_isHundred) {
      return '${ms.battingTeamName} scored ${inn.totalRuns}/${inn.wickets} (${inn.balls} balls)';
    }
    return '${ms.battingTeamName} scored ${inn.totalRuns}/${inn.wickets} in ${inn.oversDisplay} overs';
  }

  void _showOpeningSelection() {
    final inn = ms.currentInningsObj;
    const ordinals = ['1st', '2nd', '3rd', '4th'];
    final inningsLabel = ordinals[(ms.currentInnings - 1).clamp(0, 3)];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        int? strikerIdx, nonStrikerIdx, bowlerIdx;
        return StatefulBuilder(builder: (ctx, setSt) {
          final cs = Theme.of(ctx).colorScheme;
          final cp = context.cp;
          final canConfirm =
              strikerIdx != null && nonStrikerIdx != null && bowlerIdx != null;

          Widget sectionLabel(String text) => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 6),
                child: Text(
                  text,
                  style: TextStyle(
                    color: cp.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
              );

          Widget playerTile({
            required int index,
            required Player p,
            required int? groupValue,
            required void Function(int) onSelect,
            bool disabled = false,
            Color? radioColor,
          }) =>
              ListTile(
                dense: true,
                enabled: !disabled,
                onTap: disabled ? null : () => onSelect(index),
                leading: _radioCircle(
                  groupValue == index,
                  disabled
                      ? cs.onSurface.withValues(alpha: 0.24)
                      : (radioColor ?? cp.accent),
                ),
                title: Text(
                  p.name,
                  style: TextStyle(
                    color: disabled
                        ? cs.onSurface.withValues(alpha: 0.3)
                        : cs.onSurface,
                    fontSize: 13,
                  ),
                ),
              );

          return AlertDialog(
            title: Text(
              '$inningsLabel Innings — Opening Selection',
              style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 16),
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    sectionLabel('STRIKER (faces first ball)'),
                    ...List.generate(
                      inn.battingTeamPlayers.length,
                      (i) => playerTile(
                        index: i,
                        p: inn.battingTeamPlayers[i],
                        groupValue: strikerIdx,
                        disabled: i == nonStrikerIdx,
                        onSelect: (v) => setSt(() => strikerIdx = v),
                      ),
                    ),
                    sectionLabel('NON-STRIKER'),
                    ...List.generate(
                      inn.battingTeamPlayers.length,
                      (i) => playerTile(
                        index: i,
                        p: inn.battingTeamPlayers[i],
                        groupValue: nonStrikerIdx,
                        disabled: i == strikerIdx,
                        onSelect: (v) => setSt(() => nonStrikerIdx = v),
                      ),
                    ),
                    sectionLabel('OPENING BOWLER'),
                    ...() {
                      final eb = inn.bowlingTeamPlayers
                          .asMap()
                          .entries
                          .where((e) => _canBowl(e.value))
                          .toList();
                      if (eb.isEmpty) {
                        return [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text('No eligible bowlers.',
                                style: TextStyle(color: cp.wicket)),
                          )
                        ];
                      }
                      return eb
                          .map((e) => ListTile(
                                dense: true,
                                onTap: () => setSt(() => bowlerIdx = e.key),
                                leading: _radioCircle(
                                    bowlerIdx == e.key, cp.wicket),
                                title: Row(children: [
                                  Flexible(
                                    child: Text(
                                      e.value.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: cs.onSurface, fontSize: 13),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _bowlerTypeBadge(e.value),
                                ]),
                              ))
                          .toList();
                    }(),
                  ],
                ),
              ),
            ),
            actions: [
              ElevatedButton(
                onPressed: canConfirm
                    ? () {
                        setState(() {
                          inn.strikerIndex = strikerIdx!;
                          inn.nonStrikerIndex = nonStrikerIdx!;
                          inn.nextBatsmanIndex = 2;
                          inn.battingTeamPlayers[strikerIdx!]
                              .hasPlayedInnings = true;
                          inn.battingTeamPlayers[strikerIdx!].battingPosition =
                              1;
                          inn.battingTeamPlayers[nonStrikerIdx!]
                              .hasPlayedInnings = true;
                          inn.battingTeamPlayers[nonStrikerIdx!]
                              .battingPosition = 2;
                          inn.currentBowlerIndex = bowlerIdx!;
                          inn.currentBowler.startNewOver();
                          inn.currentBowler.bowlingPosition = 1;
                          inn.startPartnership();
                        });
                        Navigator.pop(ctx);
                        _autoSave();
                      }
                    : null,
                child: const Text('Start Innings'),
              ),
            ],
          );
        });
      },
    );
  }

  void _startSuperOver(int round) {
    final cs = context.cs;
    final cp = context.cp;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(
          round == 1 ? 'Super Over!' : 'Super Over #$round!',
          style: TextStyle(
              color: cp.gold, fontWeight: FontWeight.bold, fontSize: 22),
          textAlign: TextAlign.center,
        ),
        content: Text(
          round == 1
              ? 'Match tied!\nEach team faces 1 over (2 wickets max) to decide the winner.'
              : 'Super over tied again!\nAnother super over will decide the winner.',
          style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.75), fontSize: 14),
          textAlign: TextAlign.center,
        ),
        actions: [
          Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _launchSuperOver(round);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: cp.gold,
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: Text(
                  round == 1 ? 'Start Super Over' : 'Start Super Over #$round'),
            ),
          ),
        ],
      ),
    );
  }

  void _launchSuperOver(int round) {
    final superSetup = MatchSetup(
      team1Name: ms.setup.team1Name,
      team2Name: ms.setup.team2Name,
      team1Players: ms.setup.team1Players,
      team2Players: ms.setup.team2Players,
      format: ms.setup.format,
      isSuperOver: true,
      customOvers: 1,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/superover'),
        builder: (_) => TossScreen(
          setup: superSetup,
          onMatchComplete: (superMs) {
            if (superMs.winnerName.isEmpty) {
              if (mounted) _startSuperOver(round + 1);
            } else {
              ms.matchResult = '${superMs.winnerName} won (Super Over)';
              ms.winnerName = superMs.winnerName;
              ms.matchOver = true;
              if (mounted) _showMatchOver();
            }
          },
        ),
      ),
    );
  }

  void _showMatchOver() {
    _clearSave();
    if (ms.setup.isSuperOver) {
      widget.onMatchComplete?.call(ms);
      if (mounted) Navigator.pop(context);
      return;
    }
    if (widget.onMatchComplete == null) HistoryDatabase.addMatch(ms);
    widget.onMatchComplete?.call(ms);
    final mom = MotmService.calculateMotm(ms);
    final cs = context.cs;
    final cp = context.cp;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('Match Over!',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: cp.gold, fontWeight: FontWeight.bold, fontSize: 24)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Trophy3D(gold: cp.gold, accent: cp.accent, size: 88),
              const SizedBox(height: 10),
              Text(
                ms.matchResult,
                style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              if (mom != null) ...[
                const SizedBox(height: 16),
                _MotmCard(mom: mom, label: 'Man of the Match'),
              ],
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ScorecardScreen(
                    state: ms,
                    onBackToTournament: widget.onMatchComplete != null
                        ? () => Navigator.popUntil(
                            context, (r) => r.settings.name == '/tournament')
                        : null,
                  ),
                ),
              );
            },
            child: const Text('View Scorecard'),
          ),
        ],
      ),
    );
  }

  // ── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final inn = ms.currentInningsObj;
    final cs = context.cs;
    final cp = context.cp;
    final isSecond =
        ms.currentInnings == 2 || (_isTest && ms.currentInnings >= 2);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${ms.battingTeamName} vs ${ms.bowlingTeamName}',
          style: TextStyle(
              color: cs.onSurface, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        actions: [
          if (_isTest && !ms.matchOver)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: cs.onSurface),
              onSelected: (v) {
                if (v == 'declare') _declareInnings();
                if (v == 'draw') _drawTestMatch();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'declare', child: Text('Declare Innings')),
                PopupMenuItem(
                    value: 'draw', child: Text('End Match as Draw')),
              ],
            ),
          if (widget.onMatchComplete == null)
            _liveCode != null
                ? GestureDetector(
                    onTap: _goLive,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 14),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const PulsingDot(),
                        const SizedBox(width: 5),
                        Text(
                          _liveCode!,
                          style: TextStyle(
                            color: cp.wicket,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ]),
                    ),
                  )
                : IconButton(
                    icon: Icon(Icons.wifi_tethering,
                        color: cs.onSurface.withValues(alpha: 0.6)),
                    tooltip: 'Go Live',
                    onPressed: _goLive,
                  ),
          TextButton.icon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => ScorecardScreen(state: ms))),
            icon: Icon(Icons.list_alt, color: cp.accent),
            label: Text('Scorecard', style: TextStyle(color: cp.accent)),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _shakeCtrl,
        builder: (_, child) {
          final dx = _shakeCtrl.isAnimating
              ? sin(_shakeCtrl.value * pi * 6) *
                  (1.0 - _shakeCtrl.value) *
                  9.0
              : 0.0;
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Stack(children: [
          Column(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                child: _milestoneMsg != null
                    ? TweenAnimationBuilder<double>(
                        key: ValueKey(_milestoneMsg),
                        tween: Tween(begin: pi / 2.2, end: 0.0),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutBack,
                        builder: (_, rx, child) => Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.002)
                            ..rotateX(rx),
                          child: child,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 9),
                          decoration: BoxDecoration(
                            color: cp.goldSoft,
                            border: Border(
                              bottom: BorderSide(
                                  color: cp.gold.withValues(alpha: 0.35)),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.emoji_events,
                                  color: cp.gold, size: 17),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _milestoneMsg!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: cp.gold,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _scoreHeader(inn),
                          const SizedBox(height: 10),
                          if (isSecond) ...[
                            _targetBar(),
                            const SizedBox(height: 10),
                          ],
                          _currentSetBar(inn),
                          const SizedBox(height: 10),
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _batsmenCard(inn)),
                                const SizedBox(width: 10),
                                Expanded(child: _bowlerCard(inn)),
                              ]),
                          const SizedBox(height: 16),
                          _overHistorySection(inn),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!ms.matchOver) _scoringPad(),
            ],
          ),
          // Celebratory / event flash overlay
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _flashCtrl,
              builder: (_, __) {
                if (_flashOpacity.value < 0.01) return const SizedBox.shrink();
                return Center(
                  child: Opacity(
                    opacity: _flashOpacity.value.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: _flashScale.value,
                      child: _buildFlash(),
                    ),
                  ),
                );
              },
            ),
          ),
          // 3D 50-run & 100-run milestone salute overlay
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _milestoneCtrl,
              builder: (_, __) {
                final val = _milestoneValue;
                if (val == null ||
                    (!_milestoneCtrl.isAnimating &&
                        _milestoneCtrl.value >= 1.0)) {
                  return const SizedBox.shrink();
                }
                return Center(
                  child: MilestoneCelebration3D(
                    milestone: val,
                    playerName: _milestonePlayer,
                    runs: _milestoneRuns,
                    progress: _milestoneCtrl.value,
                    gold: cp.gold,
                    accent: cp.accent,
                    centuryColor: cp.six,
                  ),
                );
              },
            ),
          ),
          // 3D T20 3W / ODI 4W / Test 5W bowler haul celebration overlay
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _bowlerHaulCtrl,
              builder: (_, __) {
                final w = _haulWickets;
                if (w == null ||
                    (!_bowlerHaulCtrl.isAnimating &&
                        _bowlerHaulCtrl.value >= 1.0)) {
                  return const SizedBox.shrink();
                }
                return Center(
                  child: BowlingHaulCelebration3D(
                    wickets: w,
                    bowlerName: _haulBowler,
                    runsConceded: _haulRuns,
                    overs: _haulOvers,
                    formatTag: _haulFormatTag,
                    progress: _bowlerHaulCtrl.value,
                    gold: cp.gold,
                    crimson: cp.wicket,
                    accent: cp.accent,
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _scoreHeader(Innings inn) {
    final cs = context.cs;
    final cp = context.cp;
    final String oversLine;
    if (_isHundred) {
      oversLine = '${inn.balls} / 100 balls';
    } else if (_isTest) {
      oversLine = '${inn.oversDisplay} overs · Innings ${ms.currentInnings}';
    } else {
      oversLine = '${inn.oversDisplay} / ${ms.setup.effectiveOvers} overs';
    }

    final crr = inn.balls == 0
        ? '0.00'
        : (inn.totalRuns / (inn.balls / _setSize)).toStringAsFixed(2);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              ms.battingTeamName,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.72),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.28),
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                    parent: anim, curve: Curves.easeOutCubic)),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Text(
                '${inn.totalRuns}/${inn.wickets}',
                key: ValueKey('${inn.totalRuns}-${inn.wickets}'),
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 42,
                  fontWeight: FontWeight.bold,
                  height: 1.08,
                  fontFeatures: kTabularNumbers,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$oversLine  ·  CRR $crr',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 12.5,
                fontFeatures: kTabularNumbers,
              ),
            ),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (_isHundred) ...[
              Text(
                '${100 - inn.balls} balls left',
                style: TextStyle(
                  color: cp.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFeatures: kTabularNumbers,
                ),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              'Extras: ${inn.totalExtras}',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.65),
                fontSize: 12,
                fontFeatures: kTabularNumbers,
              ),
            ),
            Text(
              'W${inn.wides} NB${inn.noBalls} B${inn.byes} LB${inn.legByes}',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.42),
                fontSize: 11,
                fontFeatures: kTabularNumbers,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: cp.accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                ms.setup.isSuperOver ? 'Super Over' : ms.setup.formatLabel,
                style: TextStyle(
                  color: cp.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _targetBar() {
    final cs = context.cs;
    final cp = context.cp;

    if (_isTest && ms.currentInnings == 4) {
      final needed = ms.runsNeeded;
      final progress = ms.target > 0
          ? (ms.innings4!.totalRuns / ms.target).clamp(0.0, 1.0)
          : 0.0;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: cp.goldSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cp.gold.withValues(alpha: 0.4)),
        ),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _statPill('Target', '${ms.target}', cp.gold),
            _statPill('Need', '$needed runs', cp.wide),
            _statPill('Opp Total',
                '${ms.runsForTeam(!ms.isTeam1BattingIn(4))}', cp.four),
          ]),
          const SizedBox(height: 8),
          _chaseProgress(progress, cp.gold),
        ]),
      );
    }

    if (_isTest && (ms.currentInnings == 2 || ms.currentInnings == 3)) {
      final batIsT1 = ms.isTeam1BattingIn(ms.currentInnings);
      final diff = ms.runsForTeam(!batIsT1) - ms.runsForTeam(batIsT1);
      final color = diff > 0 ? cp.negative : cp.positive;
      final label = diff > 0
          ? 'Trail by $diff'
          : diff < 0
              ? 'Lead by ${-diff}'
              : 'Scores Level';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cp.cardBorder),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _statPill('Opp Total', '${ms.runsForTeam(!batIsT1)}',
              cs.onSurface.withValues(alpha: 0.75)),
          _statPill('Status', label, color),
        ]),
      );
    }

    final needed = ms.runsNeeded;
    final balls = ms.ballsRemaining;
    final rrr =
        balls > 0 ? (needed / (balls / _setSize)).toStringAsFixed(2) : '—';
    final progress = ms.target > 0
        ? (ms.innings2.totalRuns / ms.target).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cp.goldSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.gold.withValues(alpha: 0.4)),
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _statPill('Target', '${ms.target}', cp.gold),
          _statPill('Need', '$needed runs', cp.wide),
          if (_isHundred)
            _statPill('Balls left', '$balls', cp.four)
          else ...[
            _statPill('Left', '${balls ~/ _setSize}.${balls % _setSize} ($balls)',
                cp.four),
            _statPill('Req RR', rrr, cp.six),
          ],
        ]),
        const SizedBox(height: 8),
        _chaseProgress(progress, cp.gold),
      ]),
    );
  }

  Widget _chaseProgress(double targetFrac, Color color) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: targetFrac),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (_, val, __) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: val,
          minHeight: 5,
          backgroundColor: color.withValues(alpha: 0.16),
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    );
  }

  Widget _statPill(String label, String value, Color color) => Column(children: [
        Text(
          label,
          style: TextStyle(
              color: context.cs.onSurface.withValues(alpha: 0.55), fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            fontFeatures: kTabularNumbers,
          ),
        ),
      ]);

  Widget _currentSetBar(Innings inn) {
    final cs = context.cs;
    final cp = context.cp;
    final label = _isHundred ? 'This set' : 'This over';
    final legalBallsInOver = inn.balls % _setSize;
    final ballsInPeriod = _isHundred ? (inn.balls % 10) : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(
              label,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_isHundred && ballsInPeriod != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  '(${ballsInPeriod + 1}/10)',
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.35),
                    fontSize: 11,
                  ),
                ),
              ),
            const Spacer(),
            // Delivery progress dots for current over/set
            Row(
              children: List.generate(_setSize, (i) {
                final filled = i < legalBallsInOver;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(left: 4),
                  width: filled ? 10 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: filled
                        ? cp.accent
                        : cs.onSurface.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: inn.ballLog.isEmpty
                ? [
                    Text(
                      'No deliveries yet in this ${_isHundred ? "set" : "over"}',
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.35),
                        fontSize: 12,
                      ),
                    )
                  ]
                : inn.ballLog
                    .asMap()
                    .entries
                    .map((e) => _AnimatedBallChip(
                          key: ValueKey('${inn.overHistory.length}-${e.key}-${e.value}'),
                          label: e.value,
                        ))
                    .toList(),
          ),
        ],
      ),
    );
  }

  Widget _ballChip(String label) {
    final cp = context.cp;
    final u = label.toUpperCase();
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
    } else if (u == 'RH') {
      bg = Colors.blueGrey;
    } else {
      bg = Colors.grey.shade700;
    }
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          fontFeatures: kTabularNumbers,
        ),
      ),
    );
  }

  Widget _batsmenCard(Innings inn) {
    return _card(
      title: 'Batsmen',
      trailing: Tooltip(
        message: 'Swap strike',
        child: InkWell(
          onTap: ms.matchOver ? null : _swapStrikeManual,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.swap_horiz, size: 14, color: context.cp.accent),
              const SizedBox(width: 3),
              Text(
                'Swap',
                style: TextStyle(
                    color: context.cp.accent,
                    fontSize: 10,
                    fontWeight: FontWeight.bold),
              ),
            ]),
          ),
        ),
      ),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(2.5),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(0.8),
          4: FlexColumnWidth(0.8),
          5: FlexColumnWidth(1.2),
        },
        children: [
          _tableHeader(['Batter', 'R', 'B', '4s', '6s', 'SR']),
          _batsmanRow(inn.striker, isStriker: true),
          _batsmanRow(inn.nonStriker, isStriker: false),
        ],
      ),
    );
  }

  TableRow _tableHeader(List<String> cols) => TableRow(
        decoration: BoxDecoration(color: context.cp.tableHeader),
        children: cols
            .map((c) => Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: Text(
                    c,
                    style: TextStyle(
                      color: context.cs.onSurface.withValues(alpha: 0.55),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ))
            .toList(),
      );

  TableRow _batsmanRow(Player p, {required bool isStriker}) {
    final sr = p.ballsFaced == 0
        ? '0.0'
        : (p.runsScored / p.ballsFaced * 100).toStringAsFixed(1);
    final cp = context.cp;
    return TableRow(
      decoration: BoxDecoration(
        color: isStriker ? cp.accentSoft : Colors.transparent,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Row(children: [
            if (isStriker)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(Icons.sports_cricket, size: 11, color: cp.accent),
              ),
            Flexible(
              child: Text(
                p.name,
                style: TextStyle(
                  color: context.cs.onSurface,
                  fontSize: 12,
                  fontWeight: isStriker ? FontWeight.bold : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
        ),
        _tc('${p.runsScored}', bold: true),
        _tc('${p.ballsFaced}'),
        _tc('${p.fours}'),
        _tc('${p.sixes}'),
        _tc(sr),
      ],
    );
  }

  Widget _tc(String text, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Text(
          text,
          style: TextStyle(
            color: context.cs.onSurface,
            fontSize: 12,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            fontFeatures: kTabularNumbers,
          ),
        ),
      );

  Widget _bowlerCard(Innings inn) {
    final b = inn.currentBowler;
    final eco = b.ballsBowled == 0
        ? '0.0'
        : (b.runsConceded / (b.ballsBowled / _setSize)).toStringAsFixed(1);
    final oDisplay = _bowlerSetsDisplay(b);
    return _card(
      title: 'Bowler',
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(2.5),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(0.8),
          4: FlexColumnWidth(1.2),
        },
        children: [
          _tableHeader(
              ['Bowler', _isHundred ? 'Balls' : 'O', 'R', 'W', 'Eco']),
          TableRow(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              child: Text(
                b.name,
                style: TextStyle(color: context.cs.onSurface, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            _tc(_isHundred ? '${b.ballsBowled}' : oDisplay),
            _tc('${b.runsConceded}'),
            _tc('${b.wicketsTaken}', bold: true),
            _tc(eco),
          ]),
        ],
      ),
    );
  }

  Widget _card({
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(
            title,
            style: TextStyle(
              color: cp.accent,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const Spacer(),
          if (trailing != null) trailing,
        ]),
        const SizedBox(height: 8),
        child,
      ]),
    );
  }

  Widget _scoringPad() {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cp.cardBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: _runKey('0', 0)),
                const SizedBox(width: 8),
                Expanded(child: _runKey('1', 1)),
                const SizedBox(width: 8),
                Expanded(child: _runKey('2', 2)),
                const SizedBox(width: 8),
                Expanded(child: _runKey('3', 3)),
                const SizedBox(width: 8),
                Expanded(
                    child: _runKey('4', 4, color: cp.four, textColor: Colors.white)),
                const SizedBox(width: 8),
                Expanded(
                    child: _runKey('6', 6, color: cp.six, textColor: Colors.white)),
              ]),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _extraKey('Wide', cp.wide, _showWideDialog),
                  _extraKey('No Ball', cp.noBall, _showNoBallDialog),
                  _extraKey('Bye', cp.bye, () => _showByeDialog(bye: true)),
                  _extraKey(
                      'Leg Bye', cp.legBye, () => _showByeDialog(bye: false)),
                  _extraKey('Wicket', cp.wicket, _showWicketDialog),
                  _undoKey(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _runKey(String label, int runs, {Color? color, Color? textColor}) {
    final cs = context.cs;
    final cp = context.cp;
    final bg = color ?? cs.surfaceContainerHighest;
    final fg = textColor ?? cs.onSurface;
    return TapScale(
      haptic: true,
      onTap: () => _addRuns(runs),
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: color == null ? Border.all(color: cp.cardBorder) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 22,
            fontWeight: FontWeight.bold,
            fontFeatures: kTabularNumbers,
          ),
        ),
      ),
    );
  }

  Widget _extraKey(String label, Color color, VoidCallback onTap) {
    return TapScale(
      haptic: true,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _undoKey() {
    final cs = context.cs;
    final enabled = _undoStack.isNotEmpty;
    return TapScale(
      onTap: enabled ? _undoLastBall : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1.0 : 0.35,
        duration: const Duration(milliseconds: 160),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.cp.cardBorder),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.undo, size: 15, color: cs.onSurface),
            const SizedBox(width: 4),
            Text(
              'Undo',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _showWideDialog() {
    final inn = ms.currentInningsObj;
    int extraRuns = 0;
    String wicketMode = 'None'; // 'None' | 'Stumped' | 'Run Out'
    bool outIsStriker = true;
    int? nextBatsman;
    int? fielderIdx;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setSt) {
        final cs = Theme.of(ctx).colorScheme;
        final cp = context.cp;
        final hasWicket = wicketMode != 'None';
        final canConfirm =
            !hasWicket || nextBatsman != null || inn.wickets >= _maxWickets - 1;
        return AlertDialog(
          title: Text('Wide',
              style: TextStyle(color: cp.wide, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Extra runs (overthrows / ran):',
                    style:
                        TextStyle(color: cs.onSurface.withValues(alpha: 0.7))),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    icon: Icon(Icons.remove, color: cs.onSurface),
                    onPressed: () {
                      if (extraRuns > 0) setSt(() => extraRuns--);
                    },
                  ),
                  Text('$extraRuns',
                      style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 24,
                          fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: Icon(Icons.add, color: cs.onSurface),
                    onPressed: () => setSt(() => extraRuns++),
                  ),
                ]),
                Divider(color: cs.outlineVariant, height: 24),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Wicket on wide:',
                      style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.7),
                          fontSize: 12)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['None', 'Stumped', 'Run Out'].map((mode) {
                    final sel = wicketMode == mode;
                    return ChoiceChip(
                      label: Text(mode),
                      selected: sel,
                      selectedColor:
                          mode == 'None' ? cp.accent : cp.wicket,
                      labelStyle: TextStyle(
                          color: sel ? Colors.white : cs.onSurface,
                          fontSize: 12),
                      onSelected: (_) => setSt(() {
                        wicketMode = mode;
                        if (mode != 'Run Out') outIsStriker = true;
                        if (mode == 'None') {
                          nextBatsman = null;
                          fielderIdx = null;
                        }
                      }),
                    );
                  }).toList(),
                ),
                if (wicketMode == 'Run Out') ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: ChoiceChip(
                        label: Text(inn.striker.name,
                            overflow: TextOverflow.ellipsis),
                        selected: outIsStriker,
                        selectedColor: cp.wicket,
                        labelStyle: TextStyle(
                            color: outIsStriker ? Colors.white : cs.onSurface,
                            fontSize: 11),
                        onSelected: (_) => setSt(() => outIsStriker = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: Text(inn.nonStriker.name,
                            overflow: TextOverflow.ellipsis),
                        selected: !outIsStriker,
                        selectedColor: cp.wicket,
                        labelStyle: TextStyle(
                            color: !outIsStriker ? Colors.white : cs.onSurface,
                            fontSize: 11),
                        onSelected: (_) => setSt(() => outIsStriker = false),
                      ),
                    ),
                  ]),
                ],
                if (hasWicket) ...[
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      wicketMode == 'Stumped'
                          ? 'Stumped by (keeper):'
                          : 'Fielder:',
                      style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.7)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButton<int>(
                    dropdownColor: cs.surface,
                    hint: Text('Select fielder',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.54))),
                    value: fielderIdx,
                    isExpanded: true,
                    items: List.generate(
                      inn.bowlingTeamPlayers.length,
                      (i) => DropdownMenuItem(
                        value: i,
                        child: Text(inn.bowlingTeamPlayers[i].name,
                            style: TextStyle(color: cs.onSurface)),
                      ),
                    ),
                    onChanged: (v) => setSt(() => fielderIdx = v),
                  ),
                  if (inn.wickets < _maxWickets - 1) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Next Batsman:',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.7))),
                    ),
                    const SizedBox(height: 6),
                    DropdownButton<int>(
                      dropdownColor: cs.surface,
                      hint: Text('Select next batsman',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.54))),
                      value: nextBatsman,
                      isExpanded: true,
                      items: List.generate(inn.battingTeamPlayers.length, (i) {
                        final p = inn.battingTeamPlayers[i];
                        if (p.isOut || p.hasPlayedInnings) return null;
                        if (i == inn.strikerIndex ||
                            i == inn.nonStrikerIndex) {
                          return null;
                        }
                        return DropdownMenuItem(
                          value: i,
                          child: Text('${i + 1}. ${p.name}',
                              style: TextStyle(color: cs.onSurface)),
                        );
                      }).whereType<DropdownMenuItem<int>>().toList(),
                      onChanged: (v) => setSt(() => nextBatsman = v),
                    ),
                  ],
                ],
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
            ),
            ElevatedButton(
              onPressed: canConfirm
                  ? () {
                      if (hasWicket) {
                        final wicketBowler = inn.currentBowler;
                        final prevBowlerWickets = wicketBowler.wicketsTaken;
                        _processWideWicket(
                          extraRuns: extraRuns,
                          isStumped: wicketMode == 'Stumped',
                          outIsStriker: outIsStriker,
                          nextBatsman: nextBatsman,
                          fielderIdx: fielderIdx,
                        );
                        HapticFeedback.heavyImpact();
                        _shakeCtrl.forward(from: 0.0);
                        if (!_triggerBowlerHaulIfReached(
                            wicketBowler, prevBowlerWickets)) {
                          _showFlash('OUT!', cp.wicket, burst: true);
                        }
                      } else {
                        _addRuns(extraRuns, wide: true);
                      }
                      Navigator.pop(ctx);
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: hasWicket ? cp.wicket : cp.wide,
                foregroundColor: Colors.white,
              ),
              child: Text(hasWicket ? 'Wide + Wicket' : 'Add Wide'),
            ),
          ],
        );
      }),
    );
  }

  void _processWideWicket({
    required int extraRuns,
    required bool isStumped,
    required bool outIsStriker,
    required int? nextBatsman,
    required int? fielderIdx,
  }) {
    _pushUndo();
    setState(() {
      final inn = ms.currentInningsObj;
      final bowler = inn.currentBowler;
      final outIdx = outIsStriker ? inn.strikerIndex : inn.nonStrikerIndex;
      final partnerIdx = outIsStriker ? inn.nonStrikerIndex : inn.strikerIndex;
      final outPlayer = inn.battingTeamPlayers[outIdx];

      inn.wides += 1 + extraRuns;
      inn.totalRuns += 1 + extraRuns;
      bowler.runsConceded += 1 + extraRuns;
      bowler.widesBowled += 1 + extraRuns;

      if (isStumped) bowler.wicketsTaken++;
      final fielderName =
          fielderIdx != null ? inn.bowlingTeamPlayers[fielderIdx].name : '';
      outPlayer.dismissalInfo = isStumped
          ? (fielderName.isNotEmpty
              ? 'st $fielderName b ${bowler.name} (wd)'
              : 'Stumped (Wide)')
          : (fielderName.isNotEmpty
              ? 'Run Out ($fielderName, wd)'
              : 'Run Out (Wide)');
      outPlayer.isOut = true;
      inn.wickets++;

      inn.fallOfWickets.add(FallOfWicket(
        wicketNumber: inn.wickets,
        score: inn.totalRuns,
        balls: inn.balls,
        batsmanName: outPlayer.name,
      ));

      inn.savePartnership(outIdx: outIdx, partnerIdx: partnerIdx);
      inn.ballLog.add(extraRuns > 0 ? 'WD+$extraRuns+W' : 'WD+W');

      if (inn.wickets < _maxWickets && nextBatsman != null) {
        if (outIsStriker) {
          inn.strikerIndex = nextBatsman;
        } else {
          inn.nonStrikerIndex = nextBatsman;
        }
        inn.battingTeamPlayers[nextBatsman].hasPlayedInnings = true;
        inn.battingTeamPlayers[nextBatsman].battingPosition = inn
                .battingTeamPlayers
                .where((p) => p.battingPosition > 0)
                .length +
            1;
        inn.startPartnership();
      }

      if (_checkWinCondition()) return;
      _isInningsOver();
    });
    _autoSave();
  }

  void _showNoBallDialog() {
    int runs = 0;
    String extraType = 'Off Bat'; // 'Off Bat' | 'Bye' | 'Leg Bye'
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setSt) {
        final cs = Theme.of(ctx).colorScheme;
        final cp = context.cp;
        return AlertDialog(
          title: Text('No Ball',
              style: TextStyle(color: cp.noBall, fontWeight: FontWeight.bold)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Runs scored on ball:',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [0, 1, 2, 3, 4, 6].map((r) {
                final sel = runs == r;
                return ChoiceChip(
                  label: Text('$r'),
                  selected: sel,
                  onSelected: (_) => setSt(() => runs = r),
                  selectedColor: cp.noBall,
                  labelStyle:
                      TextStyle(color: sel ? Colors.white : cs.onSurface),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: ['Off Bat', 'Bye', 'Leg Bye'].map((t) {
                final sel = extraType == t;
                return ChoiceChip(
                  label: Text(t),
                  selected: sel,
                  onSelected: (_) => setSt(() => extraType = t),
                  selectedColor: cp.bye,
                  labelStyle: TextStyle(
                      color: sel ? Colors.white : cs.onSurface, fontSize: 12),
                );
              }).toList(),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
            ),
            ElevatedButton(
              onPressed: () {
                _addRuns(
                  runs,
                  noBall: true,
                  bye: extraType == 'Bye',
                  legBye: extraType == 'Leg Bye',
                );
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: cp.noBall,
                foregroundColor: Colors.white,
              ),
              child: const Text('Add No Ball'),
            ),
          ],
        );
      }),
    );
  }

  void _showByeDialog({required bool bye}) {
    int runs = 1;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setSt) {
        final cs = Theme.of(ctx).colorScheme;
        final cp = context.cp;
        final color = bye ? cp.bye : cp.legBye;
        return AlertDialog(
          title: Text(bye ? 'Bye' : 'Leg Bye',
              style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Runs:',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1, 2, 3, 4].map((r) {
                final sel = runs == r;
                return ChoiceChip(
                  label: Text('$r'),
                  selected: sel,
                  onSelected: (_) => setSt(() => runs = r),
                  selectedColor: color,
                  labelStyle:
                      TextStyle(color: sel ? Colors.white : cs.onSurface),
                );
              }).toList(),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55))),
            ),
            ElevatedButton(
              onPressed: () {
                _addRuns(runs, bye: bye, legBye: !bye);
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
              ),
              child: Text('Add ${bye ? "Bye" : "Leg Bye"}'),
            ),
          ],
        );
      }),
    );
  }

  Widget _overHistorySection(Innings inn) {
    if (inn.overHistory.isEmpty) return const SizedBox.shrink();
    final setLabel = _isHundred ? 'Set' : 'Over';
    final cs = context.cs;
    return _card(
      title: '${setLabel.toUpperCase()} HISTORY',
      child: Column(
        children: inn.overHistory.asMap().entries.map((e) {
          final num = e.key + 1;
          final balls = e.value;
          final total = balls.fold<int>(
              0, (sum, b) => sum + Innings.ballTokenRuns(b));
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              SizedBox(
                width: 46,
                child: Text(
                  '$setLabel $num',
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 11,
                    fontFeatures: kTabularNumbers,
                  ),
                ),
              ),
              Expanded(
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: balls.map(_ballChip).toList(),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$total',
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.8),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFeatures: kTabularNumbers,
                ),
              ),
            ]),
          );
        }).toList(),
      ),
    );
  }
}

class _AnimatedBallChip extends StatefulWidget {
  final String label;
  const _AnimatedBallChip({super.key, required this.label});

  @override
  State<_AnimatedBallChip> createState() => _AnimatedBallChipState();
}

class _AnimatedBallChipState extends State<_AnimatedBallChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..forward();
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cp = context.cp;
    final u = widget.label.toUpperCase();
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
    } else if (u == 'RH') {
      bg = Colors.blueGrey;
    } else {
      bg = Colors.grey.shade700;
    }
    return ScaleTransition(
      scale: _scale,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(
          widget.label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            fontFeatures: kTabularNumbers,
          ),
        ),
      ),
    );
  }
}

class _FlashBurstPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _FlashBurstPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringRadius = 35.0 + progress * 95.0;
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final ringPaint = Paint()
      ..color = color.withValues(alpha: alpha * 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0 * (1.0 - progress * 0.6);
    canvas.drawCircle(center, ringRadius, ringPaint);

    final sparkPaint = Paint()..color = color.withValues(alpha: alpha * 0.85);
    for (int i = 0; i < 10; i++) {
      final angle = (i / 10.0) * 2 * pi + 0.2;
      final dist = 40.0 + progress * 82.0;
      final pt = Offset(
          center.dx + cos(angle) * dist, center.dy + sin(angle) * dist);
      canvas.drawCircle(pt, 3.2 * (1.0 - progress * 0.5), sparkPaint);
    }
  }

  @override
  bool shouldRepaint(_FlashBurstPainter old) =>
      old.progress != progress || old.color != color;
}

class _MotmCard extends StatelessWidget {
  final MotmResult mom;
  final String label;
  const _MotmCard({required this.mom, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cp.goldSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.emoji_events, color: cp.gold, size: 14),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: cp.gold,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            mom.playerName,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${mom.teamName} · ${mom.roleLabel}',
            style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.58), fontSize: 12),
          ),
          if (mom.statsLine.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              mom.statsLine,
              style: TextStyle(color: cp.accent, fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}
