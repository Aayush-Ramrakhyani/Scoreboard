# 🏏 Cricket Scoreboard

A full-featured, Flutter-powered **Cricket Scoring, Tournament & Live Broadcast App** with pure-Flutter **3D animations**, **passwordless 6-digit Email OTP** authentication, **offline + Firebase cloud sync**, and support for every cricket format from a quick T10 or The Hundred to a 5-day Test match.

---

## ✨ Features

### 🔐 Authentication & Sync
- **Passwordless 6-Digit Email OTP** — Register and sign in without passwords; verifies ownership of the email before creating the account or issuing a Firebase session token
- **Google Sign-In** — One-tap sign-in synced to Cloud Firestore
- **Offline Mode** — `Continue Offline (Local Matches)` stores active games, saved setups, and match history locally via `SharedPreferences`
- **Live Spectator Broadcast (`Watch Live`)** — Share a 6-character code so spectators follow live ball-by-ball score ticks, full scorecards, standings, fixtures, and stats in real time

### 🏆 Match & Tournament Modes
| Mode | Description |
|------|-------------|
| **Single Match** | Quick 11-a-side fixture with instant setup and Super Over tie-breaker support |
| **Series** | Multi-match bilateral series tracking total wins and draws |
| **Multi-Format Series** | Combined T20, ODI & Test series in one schedule with per-format & overall results |
| **Tri-Series** | 3 teams · double/single round-robin league → automatic Final |
| **Big Tournament** | Custom multi-group bracket: Group Stage → Super Groups → Semi-Finals → Final |
| **International Cup** | Built-in **ODI World Cup**, **T20 World Cup**, **Asia Cup**, and **Champions Trophy** across 20 national teams with pre-loaded player pools |

### 📐 Supported Formats & Rules
- **T10** — 10 overs per side (6-ball overs)
- **T20** — 20 overs per side (max 4 overs/bowler)
- **ODI** — 50 overs per side (max 10 overs/bowler)
- **The Hundred** — 100 balls per innings counted in **5-ball sets** (consecutive 2-set end rules, accurate 5-ball set NRR & economy)
- **Test Match** — 3, 4, or 5 days · 4 innings · **Declare Innings** · **End as Draw** · automatic **Follow-On** enforcement (`200` runs for 5-day Tests, `150` runs for 3/4-day Tests) with isolated 1st & 2nd innings batting/bowling scorecards
- **Super Over** — Tie-breaker 1-over / 2-wicket shootout

### 🎨 3D Animations & UI Polish
- **3D Launch Splash Screen** — Bouncing, 3D-lit spinning leather cricket ball (`CricketBall3D`) landing on a receding 3D perspective stadium pitch (`PitchGrid3DPainter`) with perspective-tilted typography
- **Dual-Sided 3D Coin Toss** — Extruded metallic gold/silver 3D coin displaying both team names (`SIDE 1` / `SIDE 2`); whichever team lands face-up wins the toss
- **3D In-Match Celebrations**:
  - **Boundaries (`4` / `6`)**: Tilted 3D badges, confetti burst, shockwave rings, and a flying 3D cricket ball
  - **Wickets (`OUT!`)**: Ball impact shattering 3 cylindrical 3D wooden stumps and launching tumbling bails
  - **Batting Milestones (`50` / `100`)**: Raised 3D willow bat salute (`CricketBat3DPainter`), sunlit rays, confetti, and 3D spinning `HALF-CENTURY!` / `CENTURY!` plaques
  - **Format Bowler Hauls**: Distinct 3D wicket-haul celebrations for **3 wickets in T20**, **4 wickets in ODI**, and **5 wickets in Test** matches
  - **Victory Celebration**: Spinning 3D championship cup (`Trophy3D`) with confetti on Match Over
- **Dual Dark & Light Themes** — High-contrast `CricketPalette` theme extension with a live **circular cutout reveal** (`toggleTheme`) and tabular numeric typography (`kTabularNumbers`)

### 🏏 Live Scoring, Teams & Scorecards
- **Ball-by-Ball Pad + 30-Step Undo** — Revert mistakes instantly with full score, bowler, over log, and celebration rollback
- **Complete Extras & Dismissals** — Wide (`Stumped` / `Run Out` + overthrows), No Ball (`Off Bat` / `Bye` / `Leg Bye`), Bye, Leg Bye, Bowled, Caught, LBW, Stumped, Hit Wicket, Run Out (with crossed-ends strike handling), Retired Hurt, Retired Out, Obstructing the Field
- **Manual Strike Swap**, automatic maiden over detection, **Man of the Match (MOTM)** & **Man of the Tournament (MOTT)** awards, and **Simulate Fixture (`Sim`)** support
- **Scorecard & Analytics** — Batting & bowling cards, over-by-over run bar chart, Fall of Wickets, Partnerships, and Saved Teams / Saved Setups libraries
- **Squad & Playing XI Management** — Auto-assign balanced squad roles, reorder players, enforce Captain/WK constraints, and swap Playing XI vs Bench with dual parabolic curved tile animations

### 📊 Tournament Stats Leaderboard
- Shared `TournamentStatsService` & responsive `TournamentStatsView` powering both Tournament Hub and Watch Live:
  - **Top-3 Podium Cards** + expandable full leaderboard (`Top 10` / `Show all`)
  - **14 Stat Categories**: `Most Runs`, `Highest Score` (`HS*` tracking), `Best SR`, `Most 4s`, `Most 6s`, `Most 100s`, `Most 50s`, `Most Wickets`, `Best Econ`, `Best Bowling`, `3W / 4W Hauls`, `Most 5W Hauls`, `Most Maidens`, and `Tournament MVP`
  - **Team Filter Chips** & tappable **Player Detail Bottom Sheet** with career-in-tournament Batting/Bowling summary grids and match-by-match performance logs

---

## 📸 Screenshots

<p float="left">
  <img src="Screenshots/Splash%20Screen.png" width="22%" />
  <img src="Screenshots/Home.png" width="22%" />
  <img src="Screenshots/Home2.png" width="22%" />
  <img src="Screenshots/Series.png" width="22%" />
</p>
<p float="left">
  <img src="Screenshots/Multi_Format.png" width="22%" />
  <img src="Screenshots/TeamName.png" width="22%" />
  <img src="Screenshots/BigTournament.png" width="22%" />
  <img src="Screenshots/BigTournament2.png" width="22%" />
</p>

---

## 📁 Project Structure

```
lib/
├── main.dart                                   # App entry · dark/light theme & circular reveal
├── models.dart                                 # Player, Innings, MatchSetup, MatchState (incl. Test & Hundred)
├── tournament_models.dart                      # Groups, brackets, NRR, Series/Cup holders
├── cup_data.dart                               # 20 national teams & International Cup config
├── saved_template.dart                         # Saved match/tournament setup templates
├── firebase_options.dart                       # FlutterFire platform configuration
├── database/
│   ├── app_database.dart                       # Active match & tournament SharedPreferences persistence
│   └── history_database.dart                   # Completed match/tournament history store
├── services/
│   ├── email_otp_service.dart                  # 6-digit Email OTP client (sendOtp / verifyOtp)
│   ├── firebase_service.dart                   # Google & Custom Token Auth + Firestore team CRUD
│   ├── live_session_service.dart               # 6-char live match broadcast & tick sync
│   ├── match_simulator.dart                    # Format-aware match simulator (T10/T20/ODI/Hundred/Test)
│   ├── motm_service.dart                       # MOTM, MOTT & aggregate MVP scoring
│   ├── template_service.dart                   # Saved setup & progress sync
│   ├── tournament_history_service.dart         # Firestore tournament history sync
│   └── tournament_stats_service.dart           # Unified stats aggregation, leaderboards & match logs
├── theme/
│   └── app_theme.dart                          # CricketPalette dark/light theme tokens & tabular figures
├── widgets/
│   ├── cricket_3d.dart                         # 3D ball, stadium pitch, bat salute, wickets, confetti & trophy
│   ├── pulsing_dot.dart                        # Live indicator dot
│   ├── tap_scale.dart                          # Tactile TapScale & StaggeredEntrance animations
│   └── tournament_stats_view.dart              # Responsive leaderboard, podium, filters & player sheet
└── screens/
    ├── splash_screen.dart                      # 3D launch animation screen
    ├── login_screen.dart                       # Passwordless 6-digit Email OTP + Google Sign-In
    ├── mode_select_screen.dart                 # Home dashboard & resume cards
    ├── setup_screen.dart                       # Quick match setup
    ├── series_setup_screen.dart                # Bilateral series setup
    ├── multi_format_series_setup_screen.dart   # Multi-format series setup
    ├── tri_series_setup_screen.dart            # Tri-series setup
    ├── big_tournament_setup_screen.dart        # Custom bracket tournament wizard
    ├── international_cup_setup_screen.dart     # World Cup / Asia Cup / Champions Trophy setup
    ├── squad_entry.dart                        # Reusable squad editor & role auto-balancer
    ├── squad_review_screen.dart                # Pre-cup squad editor
    ├── playing_xi_screen.dart                  # Playing XI vs Bench curved swap selector
    ├── toss_screen.dart                        # 3D dual-team coin toss
    ├── match_screen.dart                       # Live scorer, Undo, Test controls & 3D celebrations
    ├── scorecard_screen.dart                   # Full scorecard, over runs chart, FOW & partnerships
    ├── tournament_home_screen.dart             # Fixtures, Standings, Squads & Stats hub
    ├── watch_live_screen.dart                  # Live spectator viewer
    ├── my_teams_screen.dart                    # Saved teams manager
    ├── saved_templates_screen.dart             # Saved tournament/match setups
    └── history_screen.dart                     # Match & tournament history browser
functions/
├── index.js                                    # Cloud Functions: sendEmailOtp & verifyEmailOtp
├── package.json                                # Node 20 Firebase Admin + Nodemailer dependencies
└── .env.example                                # SMTP configuration template
test/
├── cricket_rules_test.dart                     # Cricket rules, NRR, DB serialization, Stats & OTP unit tests
└── widget_test.dart                            # 3D Splash, 3D Toss, 3D Milestones/Hauls, Stats & OTP UI tests
```

---

## 🚀 Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) `>=3.4.4`
- Dart `>=3.4.4 <4.0.0`
- [Node.js 20](https://nodejs.org/) & [Firebase CLI](https://firebase.google.com/docs/cli) (only needed if deploying Cloud Functions for live Email OTP)

### Run Flutter App Locally

```bash
# Install Dart/Flutter dependencies
flutter pub get

# Static analysis & automated tests
flutter analyze
flutter test

# Run on Chrome (web), Android, iOS, or Windows
flutter run -d chrome
flutter run -d android
flutter run -d windows
```

### Deploy Email OTP Cloud Functions & Firestore Rules *(optional for live OTP emails)*
1. Copy `functions/.env.example` to `functions/.env` and add your SMTP host, sender email, and app password.
2. Ensure your Firebase project is on the **Blaze plan** (required for outbound Cloud Functions SMTP requests).
3. Install Cloud Functions packages and deploy (in Windows PowerShell, quote comma-separated `--only` targets):

```powershell
cd functions
npm install
cd ..
firebase deploy --project scoreboard-b978a --only "functions,firestore:rules"
```

---

## 🛠️ Tech Stack

| Layer | Technology |
|-------|-----------|
| Framework | Flutter (Dart `>=3.4.4 <4.0.0`, Material 3) |
| 3D & Motion | Custom pure-Flutter `Matrix4` 3D transforms & `CustomPainter` projections |
| Auth & Cloud | `firebase_auth`, `cloud_firestore`, `google_sign_in`, custom-token Email OTP (`http`) |
| Backend Functions | Firebase Cloud Functions (Node 20), `firebase-admin`, `nodemailer` |
| Local Persistence | `shared_preferences` |
| Testing | `flutter_test`, `http/testing` (`MockClient`) |

---

## 📌 Project Ownership & Enquiries

This is a personal project developed and maintained by me.

If you're interested in purchasing this project or acquiring the rights to use it commercially, feel free to contact me to discuss the details.

---

## License

MIT License — see LICENSE file.

> **Note:** Built with Flutter & Firebase. Feel free to reach out for collaboration or questions: **aayushr7777@gmail.com**
