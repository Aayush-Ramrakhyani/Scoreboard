import 'dart:math';
import 'package:flutter/material.dart';
import '../models.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'squad_entry.dart' show showTeamPickerSheet;
import 'toss_screen.dart';

// ── per-player mutable setup state ───────────────────────────────────────────
class _PlayerSetup {
  final TextEditingController nameCtrl;
  PlayerRole role;
  BowlerType? bowlerType;
  bool isCaptain;
  bool isWicketKeeper; // forces role = batter

  _PlayerSetup(String defaultName)
      : nameCtrl = TextEditingController(text: defaultName),
        role = PlayerRole.batter,
        isCaptain = false,
        isWicketKeeper = false;

  bool get needsBowlerType =>
      role == PlayerRole.bowler || role == PlayerRole.allRounder;
}

// ── screen ────────────────────────────────────────────────────────────────────

/// Quick-match setup: configure two teams with up to 11 players, pick format,
/// overs, and pitch. Navigates to [TossScreen] when both teams are ready.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _team1NameCtrl = TextEditingController(text: 'Team A');
  final _team2NameCtrl = TextEditingController(text: 'Team B');
  MatchFormat _format = MatchFormat.t20;
  int _days = 5;

  late final List<_PlayerSetup> _team1;
  late final List<_PlayerSetup> _team2;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _team1 = List.generate(11, (i) => _PlayerSetup('Player ${i + 1}'));
    _team2 = List.generate(11, (i) => _PlayerSetup('Player ${i + 1}'));
  }

  @override
  void dispose() {
    _tabController.dispose();
    _team1NameCtrl.dispose();
    _team2NameCtrl.dispose();
    for (final p in _team1) {
      p.nameCtrl.dispose();
    }
    for (final p in _team2) {
      p.nameCtrl.dispose();
    }
    super.dispose();
  }

  // ── validation ────────────────────────────────────────────────────────────

  String? _validateTeam(List<_PlayerSetup> players, String teamName) {
    if (players.any((p) => p.nameCtrl.text.trim().isEmpty)) {
      return 'Fill all player names for $teamName';
    }
    final wkCount = players.where((p) => p.isWicketKeeper).length;
    if (wkCount > 1) return '$teamName can have only one Wicket Keeper';
    final cCount = players.where((p) => p.isCaptain).length;
    if (cCount > 1) return '$teamName can have only one Captain';
    final missingType =
        players.where((p) => p.needsBowlerType && p.bowlerType == null).length;
    if (missingType > 0) {
      return 'Pick Fast or Spin for every Bowler / All-Rounder in $teamName';
    }
    return null;
  }

  void _startMatch() {
    final t1 = _team1NameCtrl.text.trim();
    final t2 = _team2NameCtrl.text.trim();
    if (t1.isEmpty || t2.isEmpty) { _snack('Please enter both team names'); return; }
    final err1 = _validateTeam(_team1, t1);
    if (err1 != null) { _snack(err1); return; }
    final err2 = _validateTeam(_team2, t2);
    if (err2 != null) { _snack(err2); return; }

    final setup = MatchSetup(
      team1Name: t1,
      team2Name: t2,
      team1Players: _team1.map(_toInfo).toList(),
      team2Players: _team2.map(_toInfo).toList(),
      format: _format,
      days: _days,
    );
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => TossScreen(setup: setup)),
    );
  }

  PlayerInfo _toInfo(_PlayerSetup p) => PlayerInfo(
        name: p.nameCtrl.text.trim(),
        role: p.isWicketKeeper ? PlayerRole.batter : p.role,
        bowlerType: p.bowlerType,
        isCaptain: p.isCaptain,
        isWicketKeeper: p.isWicketKeeper,
      );

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _loadTeamInto(
      BuildContext ctx, TextEditingController nameCtrl, List<_PlayerSetup> squad) async {
    final team = await showTeamPickerSheet(ctx);
    if (team == null || !mounted) return;
    final count = min(11, team.players.length);
    setState(() {
      nameCtrl.text = team.name;
      for (var i = 0; i < count; i++) {
        final p = team.players[i];
        squad[i].nameCtrl.text = p.name;
        squad[i].isWicketKeeper = p.isWicketKeeper;
        squad[i].role = p.isWicketKeeper ? PlayerRole.batter : p.role;
        squad[i].bowlerType = p.bowlerType;
        squad[i].isCaptain = p.isCaptain;
      }
    });
    if (team.players.length > 11 && mounted) {
      _snack('Loaded first 11 players from ${team.name} for Quick Match');
    }
  }

  void _autoAssignQuickRoles(List<_PlayerSetup> squad) {
    setState(() {
      if (!squad.any((p) => p.isCaptain)) squad.first.isCaptain = true;
      var hasWk = squad.any((p) => p.isWicketKeeper);
      for (int i = 0; i < squad.length; i++) {
        final p = squad[i];
        if (!hasWk && i == 1) {
          p.isWicketKeeper = true;
          p.role = PlayerRole.batter;
          p.bowlerType = null;
          hasWk = true;
        } else if (!p.isWicketKeeper) {
          if (i < 5) {
            p.role = PlayerRole.batter;
            p.bowlerType = null;
          } else if (i < 7) {
            p.role = PlayerRole.allRounder;
            p.bowlerType ??= i.isEven ? BowlerType.fast : BowlerType.spin;
          } else {
            p.role = PlayerRole.bowler;
            p.bowlerType ??= i == 7 ? BowlerType.spin : BowlerType.fast;
          }
        }
      }
    });
  }

  // ── player card ───────────────────────────────────────────────────────────

  Widget _buildPlayerList(List<_PlayerSetup> players, Color accentColor) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      itemCount: 11,
      itemBuilder: (_, i) {
        final p = players[i];
        return StatefulBuilder(
          builder: (ctx, setSt) {
            final wkTaken = players
                .asMap()
                .entries
                .any((e) => e.key != i && e.value.isWicketKeeper);
            final captainTaken = players
                .asMap()
                .entries
                .any((e) => e.key != i && e.value.isCaptain);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── name + badge preview ──────────────────────────────
                  Row(children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: accentColor,
                      child: Text('${i + 1}',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: accentColor.computeLuminance() > 0.5
                                  ? Colors.black
                                  : Colors.white)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: p.nameCtrl,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface, fontSize: 14),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          hintText: 'Player name',
                          hintStyle:
                              TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
                          enabledBorder: OutlineInputBorder(
                            borderSide:
                                BorderSide(color: Theme.of(context).colorScheme.surface),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(
                                color: Theme.of(context).colorScheme.primary, width: 1.5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).scaffoldBackgroundColor,
                        ),
                      ),
                    ),
                    // live badge preview
                    ..._buildBadgesFromSetup(p)
                        .map((b) => Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: _badgeChip(b.label, b.color),
                            )),
                  ]),

                  const SizedBox(height: 10),

                  // ── playing role ──────────────────────────────────────
                  _sectionLabel('PLAYING ROLE'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _roleChip(
                        label: 'Batter',
                        selected: p.role == PlayerRole.batter,
                        color: const Color(0xFF388E3C),
                        // WK forces batter — chip is locked, just show selected
                        locked: p.isWicketKeeper,
                        onTap: p.isWicketKeeper
                            ? null
                            : () => setSt(() {
                                  p.role = PlayerRole.batter;
                                  p.bowlerType = null;
                                }),
                      ),
                      _roleChip(
                        label: 'Bowler',
                        selected: p.role == PlayerRole.bowler,
                        color: const Color(0xFFBF360C),
                        locked: p.isWicketKeeper,
                        onTap: p.isWicketKeeper
                            ? null
                            : () => setSt(() {
                                  p.role = PlayerRole.bowler;
                                }),
                      ),
                      _roleChip(
                        label: 'All-Rounder',
                        selected: p.role == PlayerRole.allRounder,
                        color: const Color(0xFF6A1B9A),
                        locked: p.isWicketKeeper,
                        onTap: p.isWicketKeeper
                            ? null
                            : () => setSt(() {
                                  p.role = PlayerRole.allRounder;
                                }),
                      ),
                    ],
                  ),

                  // ── bowler type ───────────────────────────────────────
                  if (p.needsBowlerType) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Text('Type:',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54), fontSize: 12)),
                      const SizedBox(width: 8),
                      _bowlerTypeChip(
                          p, BowlerType.fast, 'Fast', setSt),
                      const SizedBox(width: 6),
                      _bowlerTypeChip(
                          p, BowlerType.spin, 'Spin', setSt),
                    ]),
                  ],

                  const SizedBox(height: 10),
                  Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
                  const SizedBox(height: 10),

                  // ── designations ──────────────────────────────────────
                  _sectionLabel('DESIGNATION'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _toggleChip(
                        label: 'Wicket Keeper',
                        icon: Icons.sports_cricket,
                        active: p.isWicketKeeper,
                        color: const Color(0xFF1565C0),
                        disabled: wkTaken,
                        onTap: wkTaken
                            ? null
                            : () => setSt(() {
                                  p.isWicketKeeper = !p.isWicketKeeper;
                                  if (p.isWicketKeeper) {
                                    // WK must be a batter
                                    p.role = PlayerRole.batter;
                                    p.bowlerType = null;
                                  }
                                }),
                      ),
                      _toggleChip(
                        label: 'Captain',
                        icon: Icons.star,
                        active: p.isCaptain,
                        color: const Color(0xFFF9A825),
                        disabled: captainTaken,
                        onTap: captainTaken
                            ? null
                            : () => setSt(() {
                                  p.isCaptain = !p.isCaptain;
                                }),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── chip builders ─────────────────────────────────────────────────────────

  Widget _sectionLabel(String text) => Text(text,
      style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5));

  Widget _roleChip({
    required String label,
    required bool selected,
    required Color color,
    required bool locked,
    required VoidCallback? onTap,
  }) {
    final dim = locked && !selected;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? color : dim ? Theme.of(context).colorScheme.outlineVariant : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected
                    ? Colors.white
                    : dim
                        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)
                        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }

  Widget _bowlerTypeChip(
      _PlayerSetup p, BowlerType type, String label, StateSetter setSt) {
    final sel = p.bowlerType == type;
    final color =
        type == BowlerType.fast ? Colors.deepOrange : Colors.indigo;
    return GestureDetector(
      onTap: () => setSt(() => p.bowlerType = type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: sel ? color : Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? color : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
        ),
        child: Text(label,
            style: TextStyle(
                color: sel ? Colors.white : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
                fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }

  Widget _toggleChip({
    required String label,
    required IconData icon,
    required bool active,
    required Color color,
    required bool disabled,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha:0.85) : Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: active
                  ? color
                  : disabled
                      ? Theme.of(context).colorScheme.outlineVariant
                      : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(active ? Icons.check_circle : icon,
                size: 14,
                color: active
                    ? Colors.white
                    : disabled
                        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)
                        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.54)),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    color: active
                        ? Colors.white
                        : disabled
                            ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.24)
                            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    fontSize: 12,
                    fontWeight: active ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      ),
    );
  }

  Widget _badgeChip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.bold)),
      );

  List<({String label, Color color})> _buildBadgesFromSetup(
      _PlayerSetup p) {
    final list = <({String label, Color color})>[];
    if (p.isWicketKeeper) {
      list.add((label: 'WK', color: const Color(0xFF1565C0)));
    }
    if (p.isCaptain) {
      list.add((label: 'C', color: const Color(0xFFF9A825)));
    }
    if (p.role == PlayerRole.batter) {
      list.add((label: 'Bat', color: const Color(0xFF2E7D32)));
    }
    if (p.role == PlayerRole.bowler && p.bowlerType != null) {
      list.add((
        label: p.bowlerType == BowlerType.fast ? 'Fast' : 'Spin',
        color: p.bowlerType == BowlerType.fast
            ? const Color(0xFFBF360C)
            : const Color(0xFF4527A0),
      ));
    }
    if (p.role == PlayerRole.allRounder && p.bowlerType != null) {
      list.add((
        label: p.bowlerType == BowlerType.fast ? 'AR-F' : 'AR-S',
        color: p.bowlerType == BowlerType.fast
            ? const Color(0xFFBF360C)
            : const Color(0xFF6A1B9A),
      ));
    }
    return list;
  }

  // ── main scaffold ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quick Match Setup'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: cs.onSurface,
          unselectedLabelColor: cs.onSurface.withValues(alpha: 0.5),
          indicatorColor: cp.accent,
          tabs: const [
            Tab(text: 'Match Info'),
            Tab(text: 'Team 1 Players'),
            Tab(text: 'Team 2 Players'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                _infoCard(),
                const SizedBox(height: 20),
                _field(_team1NameCtrl, 'Team 1 Name', Icons.groups),
                const SizedBox(height: 14),
                _field(_team2NameCtrl, 'Team 2 Name', Icons.groups_2),
                const SizedBox(height: 18),
                _formatPicker(),
                const SizedBox(height: 28),
                TapScale(
                  onTap: _startMatch,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _startMatch,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      child: const Text('Start Match'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(children: [
            _teamHeader(_team1NameCtrl, cp.accent, _team1),
            Expanded(child: _buildPlayerList(_team1, cp.accent)),
          ]),
          Column(children: [
            _teamHeader(_team2NameCtrl, cp.four, _team2),
            Expanded(child: _buildPlayerList(_team2, cp.four)),
          ]),
        ],
      ),
    );
  }

  Widget _infoCard() {
    final cs = context.cs;
    final cp = context.cp;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cp.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.sports_cricket, color: cp.accent, size: 22),
            const SizedBox(width: 10),
            Text('Match Setup',
                style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 15)),
          ]),
          const SizedBox(height: 8),
          Text(
            '• Each player has a Playing Role (Batter / Bowler / All-Rounder)\n'
            '• Bowler & All-Rounder must pick Fast or Spin\n'
            '• Wicket Keeper designation forces Batter role\n'
            '• Only one WK and one Captain per team',
            style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.65),
                fontSize: 12.5,
                height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _formatPicker() {
    final cs = context.cs;
    final cp = context.cp;
    const formats = [
      (MatchFormat.t10, 'T10', '10 overs'),
      (MatchFormat.t20, 'T20', '20 overs'),
      (MatchFormat.odi, 'ODI', '50 overs'),
      (MatchFormat.hundred, 'The Hundred', '100 balls'),
      (MatchFormat.test, 'Test', '2 innings each'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MATCH FORMAT',
            style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.55),
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5)),
        const SizedBox(height: 10),
        ...formats.map((f) {
          final sel = _format == f.$1;
          return TapScale(
            onTap: () => setState(() => _format = f.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: sel ? cp.accentSoft : cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: sel ? cp.accent : cp.cardBorder,
                  width: sel ? 1.6 : 1,
                ),
              ),
              child: Row(children: [
                Icon(
                    sel ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: sel
                        ? cp.accent
                        : cs.onSurface.withValues(alpha: 0.38),
                    size: 20),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.$2,
                      style: TextStyle(
                          color: cs.onSurface,
                          fontWeight:
                              sel ? FontWeight.bold : FontWeight.w500,
                          fontSize: 14)),
                  Text(f.$3,
                      style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.5),
                          fontSize: 11)),
                ]),
              ]),
            ),
          );
        }),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _format == MatchFormat.test
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Text('NUMBER OF DAYS',
                        style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.55),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5)),
                    const SizedBox(height: 8),
                    Row(
                        children: [3, 4, 5].map((d) {
                      final sel = _days == d;
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: GestureDetector(
                          onTap: () => setState(() => _days = d),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 10),
                            decoration: BoxDecoration(
                              color: sel ? cp.accentSoft : cs.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: sel ? cp.accent : cp.cardBorder),
                            ),
                            child: Text('$d days',
                                style: TextStyle(
                                    color: cs.onSurface,
                                    fontWeight: sel
                                        ? FontWeight.bold
                                        : FontWeight.normal)),
                          ),
                        ),
                      );
                    }).toList()),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon,
      {bool numeric = false}) {
    final cs = context.cs;
    final cp = context.cp;
    return TextField(
      controller: ctrl,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: cs.onSurface),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: cp.accent),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: cp.cardBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: cp.accent, width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        filled: true,
        fillColor: cs.surface,
      ),
    );
  }

  Widget _teamHeader(TextEditingController ctrl, Color color, List<_PlayerSetup> squad) =>
      ValueListenableBuilder(
        valueListenable: ctrl,
        builder: (ctx, __, ___) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          color: color.withValues(alpha: 0.14),
          child: Row(children: [
            Expanded(
              child: Text(
                ctrl.text.isEmpty ? 'Team' : ctrl.text,
                style: TextStyle(
                    color: context.cs.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 16),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: context.cp.accent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.auto_fix_high, size: 15),
              label: const Text('Balance', style: TextStyle(fontSize: 12)),
              onPressed: () => _autoAssignQuickRoles(squad),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: context.cs.onSurface.withValues(alpha: 0.75),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.file_download_outlined, size: 15),
              label: const Text('Load', style: TextStyle(fontSize: 12)),
              onPressed: () => _loadTeamInto(ctx, ctrl, squad),
            ),
          ]),
        ),
      );
}
