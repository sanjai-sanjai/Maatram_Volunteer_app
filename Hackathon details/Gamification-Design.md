# Maatram Volunteer Quest: Gamification Design

## 1. Principle
Gamify the **whole volunteer journey you already built**, not just add a points page.
Every screen becomes part of one game loop. Rewards are given only for **verified, quality, fair** contribution, never for spam or rushing.

## 2. The core game loop
DISCOVER (Opportunities) → COMMIT (Register / Waitlist) → PREPARE (Guide + Briefing) → ACT (Geo-attendance + Proof) → VERIFY (Coordinator approves) → REWARD (Seeds + XP + Badge) → RECOGNISE (Thank-you, LinkedIn, Ripple) → RETURN (next quest, season pass)

## 3. Game elements (one simple system, Maatram-flavoured)
| Element | Name | What it is | How it's earned |
|---|---|---|---|
| Points | **Impact Seeds 🌱** | Main currency (fits Maatram = "change") | Only after coordinator verification |
| XP / Level | **Trust Ladder** | Explorer → Field Verifier → Mock Interviewer → Panelist → Mentor | Reliability + quality rating + training |
| Quests | **Event Quest** | Each event = a 3-stage quest: Before / During / After | Finish all steps = quest complete |
| Missions | **Weekly Missions** | Small goals: "Read 1 guide", "Help a first-timer", "Finish a tele-verification" | Refresh weekly |
| Season | **Season Pass** | Admissions Season, Verification Season, Bootcamp Season | Tiers unlock rewards; active seasons = consistency |
| Badges | **Role Badges** | Maatram-specific (see section 5) | Milestones |
| Teams | **Leagues** | College league, District league, Employer league | Team Seeds total |
| Fairness | **Fair Turn credits** ✅ built | Priority when you missed a full slot | Being turned away |
| Meaning | **Ripple Tree** | Lives touched by your work | Your verified student succeeds/volunteers |
| Rewards | **Reward Store + Hall of Fame** | Seeds → certificates, Maatram merch, mentor sessions | Spend Seeds; top seasons enter Hall of Fame |

## 4. Points table (Impact Seeds)
| Action | Seeds |
|---|---|
| Read event guide + attend briefing | +5 |
| Verified attendance (geo + camera task) | +10 per hour |
| Geotagged proof photo approved | +10 |
| Home/physical verification completed with quality ≥ 4★ | +40 |
| Telephone verification (Pocket task) | +15 |
| Mock interview conducted | +30 · Admission panel +50 |
| Helped a first-timer (buddy) | +20 |
| Cancelled ≥ 48 h early (slot freed for waitlist) | +5 (honesty bonus) |
| No-show without notice | −20 and reliability drops |
| Ripple: your verified student got admitted / became a volunteer | +25 / +100 |

**Quality multiplier:** coordinator rating 5★ = ×1.5, 3★ = ×1, below 3★ = ×0.5 → stops rushing.
**Anti-gaming:** nothing counts until a coordinator approves; chat messages earn 0.

## 5. Maatram-specific badges
First Step · School Ambassador (3 school visits) · Truth Seeker (5 verifications) · Interview Guru (5 mocks) · Panel Voice · Rain or Shine (verification in rural area) · Buddy (helped 3 first-timers) · Pay It Forward (Maatram alumnus who volunteers) · Season Champion · Ripple Maker (a student you verified became a volunteer).

## 6. Where to put it in YOUR existing screens
| Existing screen | Gamification to add |
|---|---|
| **Dashboard** | Seeds balance, level bar, Season Pass progress, today's Weekly Missions, "Your Ripple" card |
| **Opportunities list** | Each card shows reward "+40 🌱", unlock lock 🔒 for higher-level roles, Fair Turn badge |
| **Opportunity details** | Quest preview (Before/During/After steps + Seeds), waitlist with Fair Turn ✅ |
| **Registration success** | "Quest accepted!" animation, quest added to Active Quests |
| **Event guide / briefing** | Step 1 tick + 5 Seeds |
| **Community / chat** | Team quest bar ("Team 24/30 hours"), Buddy pairing for first-timers |
| **Geo-attendance + proof** | Step 2 tick, live timer → Seeds counter |
| **Coordinator approval (admin)** | Quality ★ rating → multiplier; approval releases Seeds |
| **Thank-you / success** | Level-up / badge unlock animation, LinkedIn post with consent toggle |
| **Impact Arena** | Tabs: Individual · College · District · Employer league; season filter; "Most Improved" and "First-timer of the week" boards (fair, not only top 10) |
| **Profile** | Trust Ladder ✅, badge wall, Ripple Tree, Reward Store, Hall of Fame entry |
| **Admin reports** | Equity Meter, Drift Radar, season consistency, employer hours report, do-not-contact list |

## 7. Why this is different from other teams
1. **Fairness is part of the game** (Fair Turn credits + Most Improved boards), so newcomers can win too.
2. **Quality beats quantity** (coordinator ★ multiplier, no-show penalty), which protects students.
3. **Real unlocks** (Trust Ladder opens real Maatram roles), not just cosmetic badges.
4. **Meaning loop** (Ripple Tree) built on Maatram's own beneficiary → volunteer cycle.
5. **Seasons, not streaks**, matching how Maatram actually works.

## 8. Build plan (frontend mock data)
1. Seeds + points table in mock.ts, Seeds counter in MaatramState
2. Dashboard: Seeds, level, Season Pass, Weekly Missions
3. Event Quest tracker (details → attendance → proof → approval)
4. Reward/level-up popup on success screens
5. Impact Arena leagues + Most Improved
6. Profile badge wall + Ripple Tree + Reward Store
7. Admin quality rating + Equity Meter + Drift Radar
