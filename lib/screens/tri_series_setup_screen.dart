import 'package:flutter/material.dart';
import '../tournament_models.dart';
import '../saved_template.dart';
import '../services/template_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'squad_entry.dart';
import 'tournament_home_screen.dart';

/// Setup wizard for a tri-nation series (round-robin group stage + final).
/// Optionally pre-fills from a saved [templateName].
class TriSeriesSetupScreen extends StatefulWidget {
  final String? templateName;
  const TriSeriesSetupScreen({super.key, this.templateName});
  @override
  State<TriSeriesSetupScreen> createState() => _TriSeriesSetupScreenState();
}

class _TriSeriesSetupScreenState extends State<TriSeriesSetupScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _names = [
    TextEditingController(text: 'Team A'),
    TextEditingController(text: 'Team B'),
    TextEditingController(text: 'Team C'),
  ];
  MatchFormat _format = MatchFormat.t20;
  late final List<List<PlayerSetupData>> _squads;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _squads = List.generate(
        3, (_) => List.generate(18, (i) => PlayerSetupData('Player ${i + 1}')));
  }

  @override
  void dispose() {
    _tab.dispose();
    for (final c in _names) {
      c.dispose();
    }
    for (final sq in _squads) {
      for (final p in sq) {
        p.dispose();
      }
    }
    super.dispose();
  }

  void _start() {
    final names = _names.map((c) => c.text.trim()).toList();
    if (names.any((n) => n.isEmpty)) { _snack('Enter all three team names'); return; }
    for (int i = 0; i < 3; i++) {
      final err = validateSquad(_squads[i], names[i], min: 18, max: 21);
      if (err != null) { _snack(err); return; }
    }
    final overs = switch (_format) {
      MatchFormat.t10 => 10,
      MatchFormat.t20 => 20,
      MatchFormat.odi => 50,
      _ => 20,
    };
    final players = List.generate(3, (i) => _squads[i].map((p) => p.toInfo()).toList());
    final state = TriSeriesState(
      teams: List.generate(3, (i) => TournamentTeam(name: names[i], players: players[i])),
      overs: overs,
      format: _format,
    );

    final tName = widget.templateName ?? names.join(' / ');
    final now = DateTime.now().millisecondsSinceEpoch;
    TemplateService.save(SavedTemplate(
      id: TemplateService.newId(),
      name: tName,
      type: 'triseries',
      teams: List.generate(3, (i) => TemplateTeam(name: names[i], players: players[i])),
      format: _format,
      createdAt: now,
      updatedAt: now,
    ));

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/tournament'),
        builder: (_) => TournamentHomeScreen(
          tournament: TriSeriesHolder(state),
          customTitle: '$tName – Season 1',
        ),
      ),
    );
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _loadTeam(
      BuildContext ctx, TextEditingController nameCtrl, List<PlayerSetupData> squad) async {
    final team = await showTeamPickerSheet(ctx);
    if (team == null) return;
    applyTeamToSquad(team: team, squad: squad, nameCtrl: nameCtrl, setState: setState);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Tri-Series Setup',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold)),
        bottom: TabBar(
          controller: _tab,
          labelColor: context.cs.onSurface,
          unselectedLabelColor: context.cs.onSurface.withValues(alpha: 0.5),
          indicatorColor: Colors.indigoAccent,
          tabs: [
            const Tab(text: 'Info'),
            Tab(text: _names[0].text.isEmpty ? 'Team 1' : _names[0].text),
            Tab(text: _names[1].text.isEmpty ? 'Team 2' : _names[1].text),
            Tab(text: _names[2].text.isEmpty ? 'Team 3' : _names[2].text),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildInfo(),
          ...[0, 1, 2].map((i) {
            final sq = _squads[i];
            final accent = [
              context.cp.accent,
              context.cp.four,
              context.cp.six,
            ][i];
            return Column(children: [
              _teamHeader(_names[i], accent, sq),
              Expanded(
                  child: SquadEntryWidget(
                      players: sq,
                      accentColor: accent,
                      onAddPlayer: sq.length < 21
                          ? () => setState(
                              () => sq.add(PlayerSetupData('Player ${sq.length + 1}')))
                          : null,
                      onRemovePlayer: sq.length > 18
                          ? (idx) => setState(() {
                                sq[idx].dispose();
                                sq.removeAt(idx);
                              })
                          : null)),
            ]);
          }),
        ],
      ),
    );
  }

  Widget _buildInfo() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 12),
        _infoCard(),
        const SizedBox(height: 20),
        ...[0, 1, 2].map((i) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _field(_names[i], 'Team ${i + 1} Name', Icons.groups),
            )),
        _formatPicker(),
        const SizedBox(height: 32),
        TapScale(
          onTap: _start,
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _start,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Start Tri-Series'),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _infoCard() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.indigo.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.indigoAccent.withValues(alpha: 0.35)),
        ),
        child: Text(
          '• 3 teams · each pair plays twice = 6 league matches\n'
          '• Points: Win = 2, Tie = 1, Loss = 0\n'
          '• Tiebreaker: Net Run Rate\n'
          '• Top 2 teams play the Final',
          style: TextStyle(color: context.cs.onSurface.withValues(alpha: 0.72), fontSize: 13, height: 1.6),
        ),
      );

  Widget _formatPicker() {
    const formats = [
      (MatchFormat.t10, 'T10', '10 overs'),
      (MatchFormat.t20, 'T20', '20 overs'),
      (MatchFormat.odi, 'ODI', '50 overs'),
      (MatchFormat.hundred, 'Hundred', '100 balls'),
    ];
    final cs = context.cs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MATCH FORMAT',
            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.55), fontSize: 10,
                fontWeight: FontWeight.bold, letterSpacing: 1.5)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: formats.map((f) {
            final sel = _format == f.$1;
            return GestureDetector(
              onTap: () => setState(() => _format = f.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? Colors.indigo.withValues(alpha: 0.16) : cs.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: sel ? Colors.indigoAccent : context.cp.cardBorder,
                      width: sel ? 1.5 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.$2, style: TextStyle(
                      color: cs.onSurface,
                      fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                      fontSize: 13)),
                  Text(f.$3, style: TextStyle(color: cs.onSurface.withValues(alpha: 0.5), fontSize: 11)),
                ]),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon,
      {bool numeric = false}) {
    return TextField(
      controller: ctrl,
      onChanged: (_) => setState(() {}),
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: Colors.indigoAccent),
        enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.indigo.shade700),
            borderRadius: BorderRadius.circular(10)),
        focusedBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: Colors.indigoAccent, width: 2),
            borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
      ),
    );
  }

  Widget _teamHeader(TextEditingController ctrl, Color color, List<PlayerSetupData> squad) =>
      ValueListenableBuilder(
        valueListenable: ctrl,
        builder: (ctx, __, ___) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          color: color.withValues(alpha: 0.3),
          child: Row(children: [
            Expanded(
              child: Text(ctrl.text.isEmpty ? 'Team' : ctrl.text,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.file_download_outlined, size: 15),
              label: const Text('Load', style: TextStyle(fontSize: 12)),
              onPressed: () => _loadTeam(ctx, ctrl, squad),
            ),
          ]),
        ),
      );
}
