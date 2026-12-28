# Exploring NFL winner forecasts

The app keeps its existing probabilities. These experiments measure whether adding one set of variables at a time improves pregame home margins. The gold badge is tested separately by GoldTests.swift and never uses the extra data.

## Reproduce

Use Python 3.11 or later from the repository root. Place the full nflverse schedule from https://raw.githubusercontent.com/nflverse/nfldata/master/data/games.csv at work/fullnfl.csv. From https://github.com/nflverse/nflverse-data/releases/download/ download the following files for 2012 through 2026, substituting the year for YYYY. Preserve the filenames.

| Release path | Local directory |
| --- | --- |
| pbp/play_by_play_YYYY.csv.gz | work/invest |
| snap_counts/snap_counts_YYYY.csv | work/invest |
| injuries/injuries_YYYY.csv | work/invest |
| stats_team/stats_team_week_YYYY.csv | work/factors |

Run python3 Research/plays.py then python3 Research/audit.py. Delete cached .gz.json summaries before rerunning on revised files. Source revisions may change results. The bundled games.csv fixes the scoring cutoff at December 26, 2026.

## Reading results.txt

Every row gives the variable group, correct calls, graded games and Brier score for 2023–25, then the same three values for 2026 through the cutoff. Lower Brier scores mean smaller squared probability errors. Ties and postseason outcomes are excluded from grading. We reproduce the original score model with referee adjustment off, then fit a ridge regression to its margin errors in 2,580 non-tied regular season games in 2013–22. Inputs are home minus away, with no intercept and a 2% diagonal penalty. Estimates use earlier games, generally the last 12, with 2012 as initial history. Coefficients stay fixed during evaluation. The 2026 sample was inspected while exploring combinations, so it is no longer an untouched validation set.

| Experiment | 2023–25 correct vs 527 | 2026 correct vs 143 | What was measured |
| --- | ---: | ---: | --- |
| hit_sack | +2 | +3 | Offensive and defensive hits or sacks per pass and expected points added (EPA) on those plays |
| line | +1 | +2 | Changes in linemen playing half the snaps and recent snap shares of linemen listed out |
| combined | 0 | +2 | Joint adjustment using the two groups above |
| out | −6 | +3 | Count out and prior four-game snap shares by position group |
| success | −4 | +2 | Positive EPA rates on runs and passes, offense and defense |
| redzone | −10 | +3 | Touchdowns per drive with a run or pass inside the 20 |
| halves | −1 | +2 | Second-half minus first-half EPA per play |
| special | −7 | 0 | Kick, punt, extra point and field goal EPA |
| fourth | −3 | 0 | Frequency of running or passing on fourth down |
| matchup | −7 | +2 | Mix of pass and run plays versus opposing EPA allowed |
| travel | +2 | 0 | Approximate time zones crossed and early eastern starts |
| ref | +1 | 0 | Team penalty yards weighted by the referee's previous penalties |
| bubble | +2 | 0 | Weeks 15 onward with prior win rate between 40% and 60% |
| lookahead | 0 | 0 | Model favorite by 7+ against a losing team before a .600 opponent from week 6 |
| qb_hit | −2 | 0 | Prior team EPA on hits and sacks in starts attributed to the listed QB |
| wind_scenario | 0 | 0 | Prior windy-game passing EPA by listed starter at 12+ mph observed wind |

## Limits

These are proxies. Snap shares do not measure replacement quality. Approximate player-name matches can miss absences. Historical Out reports and starter assignments lack consistent timestamps. Recorded wind is a retrospective scenario, not an archived forecast. Pressure excludes unrecorded hurries. Franchise time zones ignore travel itineraries and daylight saving. Second-half performance includes score effects. Standings and schedule flags cannot establish motivation, playoff elimination or coaching intent. Missing inputs may contribute zeros. With many tests, a few extra wins can occur by chance. No experimental adjustment is enabled automatically.

### App experiment

Version 1.7 offers the hit_sack row as an opt-in sensitivity check. Run python3 Research/pressure.py after plays.py to regenerate pressure.json for the bundled schedule. Values are passes, passes with a hit or sack, and cumulative EPA on those plays by offense. The four margin weights printed by audit.py multiply the home-minus-away differences in EPA per hit/sack allowed, EPA per hit/sack generated, fraction of passes hit/sacked on offense, and fraction hit/sacked on defense. The app requires 12 prior completed games and complete coverage for both teams. The bundled 2022 season supplies initial history.
