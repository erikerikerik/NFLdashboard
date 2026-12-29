# Fieldline

A native macOS app that projects NFL scores, win probabilities and scorers, then grades every projection against past results using earlier games only. Version 1.8.

Winner picks were right in 539 of 815 games (66.1%) in the 2023–25 regular seasons. Betting favorites won 558 (68.5%). Spread and total picks hit about 50% and do not beat the line. Treat them as context.

Open Fieldline.app on an Apple silicon Mac running macOS 14 or later. This local build is ad hoc signed and has no Developer ID notarization. The Swift package has no third-party dependencies.

## First run

Select a week and game. The crosshair returns to the next slate, favoring San Francisco when available. Times are Eastern. Save forecast stores all available picks for one game before its listed kickoff. Refresh NFL data downloads the current nflverse schedule and grades saved picks using their original lines. It also returns you to the current slate. There are no automatic downloads, accounts or wagers. The app stores games.csv and picks.json in ~/Library/Application Support/Fieldline. Back up this folder to keep your history.

## Starting quarterbacks

The model compares each listed starter with the team's last 10 starts and moves the projected margin. It is on by default. The total stays fixed. Use Change on the Starting quarterbacks card for a late switch, or choose First-time starter for a player with no NFL starts. A manual choice is saved for that game and ignored once it is final. Without a listed starter the team is unchanged.

Each quarterback carries a running average of his team's final margin in his starts, clipped to ±28 points, fading 3% per start and shrunk toward −6 with the weight of 20 starts. The gap to the average of the team's last 10 starters is multiplied by 0.674. Those settings were chosen on 2006–22.

| Regular season, All history, referees off | QB off | QB on | Betting favorite |
| --- | ---: | ---: | ---: |
| 2023–25 correct of 815 | 527 | 539 | 558 |
| 2026 correct of 228, through Dec 26 | 143 | 148 | 154 |
| 2023–25 Brier, lower is better | 0.2226 | 0.2193 | 0.2103 |
| 2026 Brier | 0.2158 | 0.2113 | 0.2116 |

The replay uses the quarterback who actually started. Before kickoff you have the listed starter, so real accuracy will be somewhat lower. Run python3 Research/quarterback.py to reproduce the table's model columns.

## Team history

Use the menu above the matchup list. Fieldline remembers the setting. It affects team scores, win probabilities, spread and total projections, live estimates, simulations and saved forecasts. The dashboard and JPEG show the home win probability under Last 3 seasons and All history. The gap is in percentage points. Different favorites means the estimates fall on opposite sides of 50%. This is a sensitivity check, not a confidence interval.

- All history is the default and retains the original 1.4 calculations.
- Current season and Last 3, 5 or 10 seasons restart the original replay at the beginning of the window. Last 3 seasons for a 2026 matchup uses 2024, 2025 and earlier days of 2026. The same window limits referee history. With no games yet, Current season starts with league priors and home advantage.
- Adaptive blends independent single-season score estimates. It assigns 40% to the season so far, 25% to the previous season, 15% to two seasons back, 12% shared equally by seasons three through five back, and 8% shared equally by earlier seasons. Missing groups redistribute proportionally. An idle team gets league priors in that season. The referee adjustment uses the full historical baseline. These experimental weights are fixed, not trained.
- Player usage and scoring-clock samples retain their shorter play-log windows. Older saved picks remain unchanged and are labeled All history.

Season replay compares all six modes on the three regular seasons preceding the latest schedule year. This table follows the referee switch and ignores the minimum-confidence filter. Select any row to apply its mode. The separate replay below uses the selected season or the longer range and includes postseason results.

In the bundled 2023–2025 comparison with referees and quarterbacks off, All history graded 64.7% of winner picks correctly, Last 3 seasons 64.4% and Adaptive 61.3% (815 graded calls each across 816 games). The comparison is retrospective and does not establish future accuracy.

## Reading the results

Season replay includes postseason games. The model freezes team ratings before each game day, then adjusts attack and defense using capped scoring residuals and regresses ratings toward average each offseason. It starts from a league average of 21.5 points per team in 1999. The home advantage is 1.9 points outside neutral sites. Lines are used to grade projections and calculate the market benchmark. A positive source spread means the home team is favored.

The model uses a fixed 13.5-point standard deviation for both margin and total. Three extra estimates use 100,000 deterministic draws of independent team scores rounded to nonnegative integers. These simulations do not model individual plays, football scoring rules, weather or injuries. Small differences between the probability and the displayed rounded score are normal. Later games use the latest completed results available, without predicting intermediate results.

Historical odds can reflect closing lines. The replay measures accuracy, not profitability. There is no guaranteed edge. Saved records use the system clock and are local, not externally audited. Refresh before saving and confirm kickoff times, especially for flex scheduling.

## Data and build

The included games.csv is a reduced-column snapshot of nflverse/nfldata, covering 1999 through the scheduled 2026 season, with results through December 26, 2026. It includes listed quarterbacks. On launch the app uses your refreshed copy unless the bundled one has more final scores. Source https://github.com/nflverse/nfldata/blob/master/data/games.csv

From the source folder run swift test -c release and ./script/build_and_run.sh --build with Xcode installed. The latter creates outputs/Fieldline.app. Run the script without --build to open it. GitHub Actions runs the same tests and build on every push.

See CHANGELOG.md for how scoring, live updates, export, gold matchups and the experiment work.

## iPhone

An iPhone version lives in the iOS folder. See iOS/README.md to put it on TestFlight.
