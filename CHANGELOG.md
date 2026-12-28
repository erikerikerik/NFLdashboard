# Changes and feature notes

## Version 1.8 · Starting quarterbacks

- Added the starting quarterback adjustment, on by default, with a manual override. See README.md.
- The matchup card shows the betting market's win chance beside the model's.
- Spread and total picks are marked as context.
- Fixed live win chances dropping at kickoff. A 70% favorite fell to about 65% with no time played. From halftime on the live model is unchanged. Tested on 1,420 games from 2021–25, accuracy at 45 minutes left and at halftime was the same or slightly better. At 52 and 37 minutes left it was about the same.
- Fixed an older refreshed schedule hiding newer results bundled with an app update.
- Removed the injury, weather and lineup details written into the app for one 49ers–Chiefs game.
- Scoring replay is calculated from your data instead of fixed text.
- Simulations and scorer estimates are kept between redraws.
- Tests and the app build run on GitHub Actions.

## Version 1.1

The referee switch affects matchups and historical replay. The source is nflverse with Football Zebras published assignments for 2026 weeks 5–16 filling gaps. See https://www.footballzebras.com/2026/12/week-16-referee-assignments-2026/ for this week. These are scheduled assignments and may change. Use Check assignments and Change for substitutions or missing names. A manual selection persists locally for the pending game and is ignored after completion. The original saved forecast retains its selected referee and switch state.

For each named referee, the model compares the actual home margin with the independent team projection for prior non-neutral games. The residual is clipped to ±28 points, summed and divided by the prior game count plus 100. At least 20 prior games are required, the adjustment is capped at ±1.5 points, and neutral games receive zero. This is an exploratory association. Teams, eras, crews and schedules may confound it. Total points stay fixed.

Check injuries & weather requests the public ESPN NFL injury feed and Open-Meteo hourly forecast for the approximate home stadium during the forecast window. The feed may list long-term reserves and is not the final active list. Neutral sites are skipped. For closed venues check the roof status. ESPN, Open-Meteo and nflverse availability may change. These requests do not transmit saved picks. The NFL and Football Zebras links open externally. Weather and injury data do not enter the model.

## Version 1.2 · Scoring forecast

Choose a game in Matchups and scroll below the score or click Scoring in the pinned navigation row. Players jumps to the full table. The score and market picks sit side by side on wider screens and stack in narrower windows. The new default window is 1240 × 750 points. macOS may restore your previous size. Click a player row to switch the clock chart to that player's probability of at least one TD or made field goal in each five-minute window. The clock counts down within the quarter. First points and First TD chart the historical opening windows across up to 540 earlier games. These are league frequencies, shared by matchups with the same history. Player windows are separate estimates. A player can score more than once, so those windows do not sum to the anytime probability.

Use Lineup to include or exclude recent players for an upcoming game. Exclusions shift scorer shares without changing team point estimates. Every game requires a manual check. The lineup is a recent usage list, not a live depth chart. A recently traded player, returning starter or new kicker can be missing or listed with an old team. Use the injury lookup on Matchups. Reset includes everyone again. Saved forecasts keep a snapshot of the original projections. Version 1.1 picks do not gain retrospective estimates.

### Data

The package includes 800 game logs from 2024 through Dec 26, 2026. The scoring summaries are derived from nflverse play-by-play at https://github.com/nflverse/nflverse-data/releases/tag/pbp . Credit to nflverse and nflfastR contributors. The app reads a local snapshot and merges updates from Application Support/Fieldline/plays-v1.json. Use Refresh NFL data for schedules and results, then Update scoring data for the selected season and up to two preceding seasons. The importer reads compressed play files and keeps regulation scoring events, carries, targets, red-zone chances and kicking summaries. Data availability and corrections depend on the feed. Previous dates only are used in replay.

### Estimates and limits

Scoring uses team projections, including the current referee setting. The team share of projected points approximates first-score share. Prior league frequencies estimate the scoring type. The player model weights the past eight team games by 0.81 per step back, requires recent activity in the last three, and uses 0.15 per target or rush, one extra point per red-zone chance and 1.3 per touchdown. Field goals use attempts. The model reserves 10% of TD share and 1% of FG share for other scorers. Per-player rates convert projected team points into opportunities using the league TD/FG mix, with seven points allocated per touchdown. Poisson probabilities estimate at least one score. Each player's timing history is smoothed with 24 league-equivalent scoring plays. These are exploratory assumptions, not guaranteed calibrated odds. Abbreviated names can collide. Passing TDs credit the receiver, not the passer. No overtime, extra points or conversions.

Scoring replay grades every completed game in the latest season with play logs when you open it. ScoringTests.testReplay fixes the bundled 230-game result with the referee switch off and no player exclusions. No injury, odds or weather data is used to fit scorer weights. The test checks top choices and does not establish improved winner accuracy or profitability.

## Version 1.3 · Live updates

Open Matchups, select a scheduled or in-progress game, and turn on Live updates. The switch starts off each session. With the switch on, the selected matchup checks ESPN's public scoreboard by game date on entry and about every 30 seconds after each request. Refresh now requests another check. Moving to another game switches the feed. Switching off or leaving Matchups stops polling. Final games stop automatically. ESPN may lag, return cached scores or be unavailable. Checked means the last successful request, not the last scoring play. If a request fails, projections are hidden until a successful retry. No picks or personal data are included in scoreboard requests.

The live estimates use the current points and time remaining. Each team's projected points are scaled to the fraction of regulation left. Additional scoring is modeled as independent three- and seven-point events, with 77% of expected points allocated to touchdowns with a kick. Until halftime this blends with a possession-based model so that the estimate at kickoff matches the pregame forecast. This experimental model assumes a steady scoring rate. It does not account for down, field position, possession, injuries, timeouts, conversion attempts, safeties or clock management. The next-score estimate can be particularly unreliable near the end zone. The original spread and total are held fixed. Overtime is scoreboard only. No live player forecasts or revised sportsbook lines are supplied. Saved forecasts are unaffected. Use Refresh NFL data once results are posted for historical grading.

## Version 1.3.1 · Actual

Turn on Actual in the matchup header to add orange results alongside the forecast. For scheduled or in-progress games it enables Live updates and requests ESPN scoring plays for the selected game at each scoreboard refresh. Turn off Live updates to stop polling. Completed games use local play logs from Update scoring data.

The orange underline and shading mark the five-minute interval for first points, first touchdown, or the selected player's matching scores. The exact game clock appears beneath the chart. Expand Actual to see all regulation scoring plays in order. Orange percentages retain their original predicted values and mark outcomes that occurred. Extra points and conversions are excluded from scorer matching. The live score may include overtime while the scoring chart covers regulation only. Feed corrections, unusual play descriptions and ambiguous abbreviated names can delay or prevent a player match. The overlay leaves saved forecasts unchanged.

## Version 1.4 · Full dashboard JPEG

On Matchups, open JPEG at the right end of the shortcuts row. Save JPEG opens a macOS save dialog. Share JPEG opens the macOS share picker with a JPEG attachment. Choose a service and recipient yourself. The app creates the image locally before showing either dialog. Sharing stages an image in a unique temporary folder. On subsequent shares Fieldline removes its staged folders older than one day.

The export is a single 2080-pixel-wide image of the selected matchup, including sections beyond the visible scroll area. It omits navigation and other games. The active Live, Actual and referee settings, selected scoring chart, player table length, and any loaded injury or weather data are reflected in the image. Select All players before exporting to include the longer list. When Actual is on, scoring plays are included even if the event list is collapsed. The time at the top is the local export time. The live panel shows the last scoreboard check. Wait for an in-progress refresh if you want its results. A saved JPEG is a static snapshot.

## Gold matchups in 1.6

A gold sparkle in the schedule identifies a regular-season pregame favorite. The displayed forecast, All history and Last 3 seasons must each give that team at least 70% before rounding. Adaptive must favor the same team. These are related versions of one model. The displayed forecast includes manual referee changes. Comparison forecasts use the published assignment and follow the referee switch. The pregame highlight stays separate from live scores and the orange Actual overlay.

The first time a qualifying game appears, a spark travels around the projected score. Subtle embers continue on later visits. Reduce Motion and JPEG exports keep the static gold outline. The first-view marker is local to this Mac user. Season replay compares the selected season and the last three complete seasons against a plain 70% cutoff, excluding ties.

With All history and the quarterback and referee adjustments off, 144 of 191 gold picks won in the 2023–25 regular seasons (75.4%). The plain cutoff had 145 wins from 193 picks (75.1%). Agreement dropped just two games, one win and one loss. Through Dec 26, 2026 the snapshot had 39 wins on 43 gold picks. With quarterbacks on, the default since 1.8, gold picks won 143 of 190 (75.3%) in 2023–25 and 43 of 54 (79.6%) in 2026. More games qualify in 2026 and the rate moves closer to the stated confidence. These are retrospective results, not a guarantee. The badge applies to winners only. It does not rate spreads, totals or individual players.

See Research/README.md for the separate factor study.

## Experimental adjustments in 1.7

Enable Experimental below the team history menu. It starts off each time the app opens. The matchup shows both home win probabilities and how many points the adjustment adds to the projected home margin. It splits the change between hit/sack frequency and the average expected points added on those plays. Each measure uses both offense and defense over the last 12 completed games per team, including playoffs. This separate window stays fixed when the team history selection changes. It counts recorded QB hits or sacks once per pass play, excluding hurries without recorded contact.

The projected total stays fixed. Team points, winner, spread, scoring estimates and live forecasts can change. The displayed winner must still qualify for Gold without the experimental adjustment. Saved picks keep their original adjustment and JPEG exports include the comparison when enabled.

Season replay shows Off versus On for the selected year using eligible games, regardless of the main confidence filter. Longer replay ranges use unchanged estimates for ineligible games. The experiment applies to regular-season games from 2023 onward, and falls back to the original forecast when inputs are missing. Use Update scoring data after refreshing NFL results to include new play logs.

The pressure model was fitted on 2013–22 margin errors using All history with referees off. It changed 527 correct winner picks to 529 of 815 in 2023–25, and 143 to 146 of 228 through December 26, 2026. Those samples informed the choice of experiment. Small differences can reflect chance. Other history and referee combinations have not been independently validated.
