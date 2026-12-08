# Missions and Someday: plan

Status: agreed; being built. Decisions are recorded in section 8. Phase 1 (rules and data) is in `HatcheryCore/Sources/HatcheryCore/Missions.swift` and the Android app's `Missions.kt`.
Applies to: Hatchery iOS and Android (the web app is frozen).

## 1. The problem

An achievable goal gets a list of one-time tasks, most of which don't need doing today. Today they sit on the daily list with "Keep until complete" and are carried onto every following day. The all-done chest counts every task on the list, carried ones included, so it's almost never earned. The list also stops saying what today is really about.

Two kinds of task were sharing one switch: things you meant to do **today** and didn't finish, and things you'll get to **some time**. The plan gives each its own home.

## 2. The idea in one paragraph

**Goals** become categories only (Fitness, Home, Reading). A new kind of thing, a **Mission**, holds one-time tasks that work towards finishing something (Move flat, Japan trip). A task in a mission, or a loose task in **Someday**, has **no day** until you give it one. With no day, it never appears on Today's list and never counts against the chest. You can still tick it whenever you do it, and it counts as done today. Give it a day, and it shows up on that day like any other task. Because undated work is easy to forget, the plan includes several "don't forget" designs (section 6).

**"Keep until complete" stays**, for the other kind: a task you meant to do today. It's like giving the task a deadline of today, missing it, and still wanting to keep track of it. It carries onto the following days in a **"From earlier"** group at the top of Today, but only counts for the chest on its own day.

## 3. The rules

### Things

| Thing | What it is | Changes |
|---|---|---|
| **Goal** | A category that never finishes | The Ongoing/Achievable switch goes; every goal is ongoing |
| **Mission** | Something you finish: a name, an optional goal it belongs to, an optional **deadline**, its tasks | New. Takes its goal's colour and icon, or its own if it has no goal |
| **Someday** | Loose one-time tasks with no mission and no day | New. A built-in list, always first on the Missions tab |
| **Task** | One-time tasks: as now, plus an optional mission, a day that may be empty, and an optional **deadline** | "Keep until complete" stays, for tasks with a day (section 3, "Keep until complete") |
| **Repeat** | As now. Repeats belong to goals, never to missions | None |

### Days

| Situation | What happens |
|---|---|
| A task with no day | Lives in its mission or in Someday. It's not on any day's list |
| Plan it (pick a day) | It moves onto that day and shows on that day's list, grouped under its goal, with its mission shown on the row |
| Un-plan it ("No day") | It goes back to its mission or Someday |
| A planned task's day passes, not done | Without "Keep until complete": it goes back to its mission or Someday with **"missed Tue 1 Dec"** on it. With it: it carries onto Today (see below) |
| A one-time task with no mission, given a day when created | As today: it stays on its own day, unless "Keep until complete" is on |

### Keep until complete

For a task you mean to do **today** (or on the day you give it) and want kept in front of you until it's done. Think of it as a deadline of its own day that you've missed, but still want to track.

| Situation | What happens |
|---|---|
| Which tasks can have it | One-time tasks with a day. Not tasks with "No day", which already wait until done |
| On its own day | A normal task on that day's list. It counts towards that day's chest like everything else |
| Its day passes, not done | It carries onto the next day, and every day after, until ticked. It shows at the top of Today in a **"From earlier"** group, marked **"from Tue"** |
| The chest on later days | A carried task **doesn't count, either way**: it can't block the chest, and it can't help reach the 3-task minimum. You missed its day and that day's chest; it shouldn't cost you every chest after |
| Ticking it | Counts for the daily quest and the streak, and records today as the done date |
| In a mission | Works the same. While it's carried it stays on Today, not in the mission's "To do", so it isn't shown twice |
| After 7 days carried | A gentle line on the row: "Still here after a week. Move it to a mission or Someday?" with one-tap buttons. Moving it turns the switch off |
| With a deadline as well | The deadline shows beside it ("due Fri"), as on any task |
| Un-ticking after the day it was done | It goes back to "From earlier" |

### Deadlines

A **day** is when you plan to do a task. A **deadline** is when it must be done by. A task can have either, both, or neither.

| Situation | What happens |
|---|---|
| Which tasks can have one | Any one-time task: in a mission, in Someday, or with a day. Repeats can't |
| A task with no day and a deadline | Stays in its mission or Someday. It is **never put on Today by itself**, so a deadline can't block the chest. It shows **"due in 3 days"** in colour from 7 days before, **"due today"** on the day, and **"overdue since Wed"** after |
| A task with a day and a deadline | Shows on its day as usual, with "due Fri" beside it |
| Planning a day after its deadline | Allowed. The plan sheet shows the deadline, and days after it are marked late |
| A task with no deadline of its own, in a mission with one | It takes the mission's deadline |
| A task deadline later than its mission's | Allowed, with a gentle note: "after Move flat's deadline". The earlier of the two counts |
| A missed planned task that still has a deadline ahead | Goes back to its mission marked "missed", still showing its deadline |
| The deadline passes, not done | It stays where it is, marked "overdue". Nothing is lost and nothing is penalised |
| Ticked | The deadline stops showing; done is done, early or late |

**A task's deadline, for ordering and marks, is the earlier of its own and its mission's.** A task in Someday, or in a mission without one, may have none.

Deadlines feed the "don't forget" designs in section 6: they decide the order of Up next (closest first), pre-tick tasks in Plan today, and can send a reminder (design C).

### Ticking and rewards

| Situation | Daily quest (1/3/5 ticks) | Streak | All-done chest |
|---|---|---|---|
| Tick a repeat or a task planned for today | counts | counts | counts (it's on today's list) |
| Tick a task with no day, from the mission, Someday or Up next | **counts** | **counts** | **doesn't count either way**: it can't block the chest, and it can't help you reach the chest's 3-task minimum |
| Tick a "Keep until complete" task carried from an earlier day | **counts** | **counts** | **doesn't count either way**, as above |
| A carried task you haven't done | none | none | **never blocks the chest** after its own day |
| Tasks in missions and Someday that you haven't done | none | none | **never block the chest** |
| Finish the last task in a mission | "Mission done" moment, plus a **mission chest** (section 6, design G) | | |

Ticking a task with no day records today as its done date. In the data it moves onto today, marked "done from the list", so history, the Progress tab and the daily star limit keep working unchanged.

## 4. The screens

All images are mockups in the app's light theme, and the data is made up.

### 4.1 Day tab: today, plus "Up next"
![Day tab](day.png)

- **"From earlier"** comes first when there is anything in it: "Keep until complete" tasks carried from earlier days, each marked "from Tue". The group doesn't count for the chest.
- Then the day's own list: repeats, and tasks planned for today. A planned mission task shows its mission under its name, e.g. "⚑ Move flat".
- The chest counts the day's own list only.
- **Up next** sits under the list (design A in section 6). It shows up to three tasks with no day, most urgent first, each with **+ Today**. It shows on today only and hides when there's nothing waiting.
- Ticking a task in Up next does it now, with no day needed. It counts for the quest and the streak.

### 4.2 Missions tab (new; the tabs become Day · Missions · Pet · Store · Progress)
![Missions tab](missions.png)

- **Someday** comes first, then missions grouped under their goal, then "No goal", then "Achieved" (folded).
- Each card shows tasks done out of the total, a progress bar, and badges:
  - days left;
  - how many are planned;
  - missed;
  - "quiet for 12 days";
  - "1 due in 4 days".
- **+** makes a new mission: name, optional goal, optional deadline.

### 4.3 A mission
![Mission page](mission.png)

- **Header:** the goal, the mission's deadline, days left, and a **pace** line ("about 1 every 2 days to make it").
- **Deadlines on rows:** "due in 3 days" in colour within 7 days, "overdue since Wed" after, and "due Fri 11 Dec" beside a planned day.
- **Planned:** tasks with a day, nearest first.
- **To do:** tasks with no day. Missed ones come first and are marked in colour; then the oldest. "waiting 3 wk" shows once a task is older than 7 days.
- **Done:** folded, with the day each was done.
- **The calendar button** on a row opens the plan sheet (4.4). Tapping the circle ticks it now.
- **Edit:** rename, change goal or date, mark achieved early, delete.

### 4.4 Planning a task
![Plan sheet](plan.png)

One tap from anywhere a task with no day appears (mission page, Someday, Up next, a long-press on Today). If the task has a deadline, the sheet shows it under the name ("Due Tue 8 Dec · 3 days left"), and days after it are marked late. The options:
- Today
- Tomorrow
- Next week
- Pick a day…
- No day

### 4.5 Adding a task
![Task form](form.png)

- **When:** Today, Pick a day, or No day. "No day" can only be chosen with **Just once**.
- **Mission:** chips appear with **Just once**. Picking a mission fills in its goal.
- **Deadline:** None, or pick a date. Shown for **Just once** tasks only.
- **Keep until complete:** the switch stays, for **Just once** tasks with a day. It's hidden when "No day" is chosen, as in the mockup, because those tasks already wait until done.
- The mission page's **+ Add task** opens this form with the mission picked and "No day" set.

## 5. Moving people's data over (once, safely)

Runs once on each phone at first launch of the new version, and again for an account's data when it signs in.

| Now | Becomes |
|---|---|
| Goal with Achievable on | A **mission** with the same name, colour, icon and achieved date. Its id is the goal's id, so two phones converting the same account write the same thing |
| Its tasks already done | Stay on their days, now marked with the mission |
| Its "keep until complete" tasks not yet done | Mission tasks with **no day**, switch off; "waiting" counts from the day they were first added. These were the "some time" kind that caused the problem |
| Its "Ready to add" presets | Mission tasks with no day. This is how most people used presets on achievable goals |
| Its repeats | Stay as repeats under **Others**. A mission has no repeats. The migration lists any it moved |
| "Keep until complete" tasks under an ongoing goal or Others, not done | **Unchanged**: they keep carrying, now in "From earlier", and stop counting for the chest after their own day |
| Everything else | Unchanged |

Engineering notes:
- **Sync:**
  - **Missions are goals.** An achievable goal (kind `"project"`) is a mission already; it gains `parentId` (its category) and `deadline`. No ids change and nothing moves.
  - **One new collection**, `undated`, for tasks with no day (Someday and missions' lists). An app from before missions never reads it.
  - Tasks gain optional fields: `deadline`, `addedOn` and `fromList`. "Missed" isn't stored: a task whose day passed undone is shown back on its list, so two phones never disagree about it.
  - Everything is additive and stamped like today's documents (see cloud-format.md).
- **Older app versions:** they won't understand missions. You're still on TestFlight, so the simplest course is to ship this **before the App Store launch** and update both phones together. After launch, it would need a minimum-version check.
- **Backup/restore** includes missions and Someday. Old backups still restore through the same conversion.
- **Tests** go in both cores, for:
  - the rules in section 3, including carried tasks and the chest;
  - the conversion, including running it twice and two phones converting at once;
  - Up next's ordering;
  - the pace and "quiet" sums;
  - deadline marks ("due in", "due today", "overdue") and their place in Up next.

## 6. Designs so undated work isn't forgotten

All of them, A to G, are in the first release (decision 6). ★ marked the ones I first recommended.

### A. Up next on Today ★
A short list under Today's tasks, shown in 4.1:
- **Picks three, closest deadline first:**
  1. Tasks with a deadline (their own, or their mission's), **soonest first**. Overdue ones are the soonest, so they lead.
  2. Then tasks with no deadline: missed ones first, then the longest waiting.
  3. Ties go to the mission you ticked least recently, so no mission is ignored.
- **Each row:** "+ Today" plans it; ticking it does it now.
- **When it hides:** with nothing waiting, or on any day but today.
- **Not in it:** "Keep until complete" tasks. They're already at the top of Today, in "From earlier".
- **Why it works:** it's in front of you every time you open the app, but it doesn't count against the chest, so it never punishes you.

### B. Ages, "missed" and "quiet" marks ★
Shown in 4.2 and 4.3:
- **"waiting 3 wk"** on tasks older than 7 days.
- **"missed Tue"** in colour on planned tasks that slipped.
- **"quiet for 12 days"** on a mission with nothing ticked or planned for 7 days.
- A small dot on the Missions tab when anything is missed or quiet.
- **Why it works:** forgotten work becomes visible without any extra screen.

### C. Deadlines and pace ★
- **Mission deadline:** optional, with days left on its card and its page. Its tasks take it unless they have an earlier one of their own.
- **Pace:** "about 1 every 2 days to make it" turns a big list into a rhythm.
- **A reminder:** three days before the date, if tasks remain: "Move flat is due Sunday and 7 tasks are left."
- **Task deadlines too:** on the morning a task is due, if it isn't done: "Cancel the broadband is due today." One notification a day at most, listing them all; a switch under Notifications.

### D. Plan today ★ (on by default, can be switched off)
Shown in the morning mockup:
![Plan today](morning.png)

- **When it shows:**
  - the first time you open the app each day, after 5am;
  - only if something is missed, due soon or waiting long;
  - at most once a day.
- **What's in it:** the same order as Up next, closest deadline first. Tasks overdue or due within 4 days are pre-ticked. "Add 2 to today" plans them; "Not today" closes it.
- **Why it works:** planning is what makes a task count towards the chest, so the chest gives a reason to plan rather than a reason to avoid it.
- **Settings:** a switch under Preferences, "Plan my day".

### E. Your pet remembers
![Pet note](room.png)

- **The note:** once a day, a pet in the room holds a note with your most urgent task with no day. "+ Today" plans it; "Later" puts it away until tomorrow.
- **Why it works:** it's on-brand, gentle, and seen whenever you visit the pet.

### F. Sunday planning nudge
- **The notification:** "9 things are waiting in your missions. Plan a few for the week?" It opens the Missions tab.
- **Settings:** under Notifications, beside the streak reminder; off by default.
- **Why it works:** it catches the weeks you don't open the app much.

### G. A chest for finishing a mission
- **The moment:** when the last task is ticked, the mission gets a "done" card, with the date it started and how many tasks it took.
- **The reward:** a mission chest of stars, scaled by size, e.g. 1 star per 3 tasks, up to 5.
- **The hidden achievement:** "Achieve a mission with at least 5 tasks" already exists, and gives Pebble. With missions, it counts tasks done rather than ticks.
- **Why it works:** it rewards finishing, which is the whole point of a mission, without loosening the daily chest.

### H. Not recommended
- **Auto-planning:** the app putting undated tasks onto days itself. It brings back the original problem, because tasks you didn't choose land on your list.
- **Red overdue counts on the app icon:** stressful, and against the app's gentle tone.

## 7. Order of work

Each phase covers both apps, English and Chinese, tests and screenshots, and goes in as its own pair of PRs.

| Phase | What | Size |
|---|---|---|
| 1 | **Rules and data:** missions, Someday, days on tasks, missed tasks, "Keep until complete" carrying into "From earlier" and its chest rule (decision 12), the reward rules, the conversion, sync and backup. No new screens yet; the conversion is switched off until Phase 2 ships | Large |
| 2 | **Screens:** Missions tab, mission page, Someday page, plan sheet, task form changes (including the deadline), Day tab changes, Up next (A), marks (B), mission and task deadlines and pace (C) | Large |
| 3 | **Don't-forget extras:** Plan today (D), the pet's note (E), the mission chest (G), the Sunday nudge (F) | Medium |

Everything ships together, in one update (decisions 6 and 14). The phases are the order of building, each its own pair of PRs, merged as they are ready but switched on together: until the last is in, the app looks and works as it does today.

## 8. Decisions

Your answers, recorded 7 Dec 2026.

| # | Question | Answer |
|---|---|---|
| 1 | Names | **Missions** and **Someday** |
| 2 | Does a missed planned mission task go back to its mission? | Yes, marked "missed". With "Keep until complete" on, it carries onto Today instead |
| 3 | Does a planned mission task count for the chest on its day? | Yes |
| 4 | Plan today on by default? | Yes, with a switch under Preferences |
| 5 | The mission chest | 1 star per 3 tasks, up to 5 |
| 6 | Which "don't forget" extras ship first? | **All of them** (A–G) in the first release |
| 7 | Can a task with no mission and no day live anywhere but Someday? | No, Someday is the one place |
| 8 | Tabs | Five: Day · Missions · Pet · Store · Progress |
| 9 | Rename Goal to Category? | Yes, wording only (the stored data keeps `goal`) |
| 10 | Deadline marks | In colour from 7 days before |
| 11 | Deadline reminders | On by default: one notification on the morning a task is due, with a switch under Notifications |
| 12 | Carried "Keep until complete" tasks and the chest | They count only on their own day, never after (explained below) |
| 13 | The 7-day nudge on carried tasks | Yes, with one-tap "Move to a mission / Someday" |
| 14 | Phase 0 first? | **No.** Everything ships together in one update; the "Keep until complete" changes go into Phase 1 |

### 12, what it means

On Tuesday you add "Post the parcel" with "Keep until complete" on, and don't get to it.
- **Tuesday:** it's one of Tuesday's tasks, so no chest on Tuesday. Fair: you didn't finish Tuesday's list.
- **Wednesday:** it carries into "From earlier". Does **Wednesday's** chest need it done too?
  - **The app today: yes,** every day until it's done. One forgotten task blocks the chest every day.
  - **Proposed: no.** Wednesday's chest needs only Wednesday's own tasks. The parcel stays at the top where you can't miss it, and ticking it still counts for the daily quest and streak.

### 14, what Phase 0 would have been

Phase 0 would have been a small update shipped **before** Missions, fixing the chest problem early:
1. carried tasks move into **"From earlier"** at the top of Today, marked "from Tue";
2. they stop counting for the chest after their own day (question 12);
3. after 7 days, "Still here after a week" shows on the row (the move buttons arrive with Missions).

You chose to ship everything together instead, so these three changes are part of Phase 1.
