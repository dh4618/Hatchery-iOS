# Launch checklist: what to review before going live

Every setting that shapes a player's experience, with its value today. The same values live
in both apps. On iOS they are in `HatcheryCore/Sources/HatcheryCore/`, and on Android in
`core/src/main/kotlin/io/github/dh4618/hatchery/core/` (in the file with the same name, `.kt`).
Pets' tiers and flags are in `art/creatures/animations.json` in this repository. Their names
and descriptions are in `Hatchery/Support/Strings+Data.swift` here and `ui/Strings.kt` in
the Android app.

**⚠ testing** marks a value that is still set for quick testing and must change before
launch. Tick a box once you've decided on a value.

*Values as of 4 December 2026.*

---

## Must decide before launch

- [ ] **Egg price**: now 1 star (⚠ testing). The plan was 10.
- [ ] **Meals per stage for each tier**: now 1, 1, 1 for every tier (⚠ testing). See section 3.
- [ ] **Cushion price**: now 3 stars (⚠ testing).
- [ ] **The two achievements that give nothing**: a 10-day streak, and a project goal with
  more than 5 tasks. Give each a pet, or remove them. See section 5.
- [ ] **Pet names and descriptions**: see section 11.

---

## 1. Earning stars: the daily quest

| ✓ | Setting | Now | Where |
|---|---|---|---|
| [ ] | Quest milestones (tasks ticked → stars) | 1 task → 1 star, 3 → 2, 5 → 2 (5 a day) | `Quest.milestones` |
| [ ] | All-done chest bonus | 1 star | `Quest.bonusStars` |
| [ ] | Tasks a day needs before the chest can open | 3 | `Quest.bonusMinimum` |
| | Most stars possible in a day | 6 (5 quest + 1 chest) | follows from the above |
| [ ] | Daily star limit under the older per-tick rule (only affects ticks from before the quest existed) | 5 | `Game.dailyStars` |

## 2. Spending stars

| ✓ | Setting | Now | Planned | Where |
|---|---|---|---|---|
| [ ] | Mystery egg price | **1 ⚠ testing** | 10 | `Game.eggPrice` |
| [ ] | Cost of one meal | 1 | – | `Game.feedCost` |
| [ ] | Eggs you can hold at once | 3 | – | `Game.maxEggs` |
| [ ] | Cushion price | **3 ⚠ testing** | not decided | `Items.swift`, the catalogue |

## 3. Growing pets: meals per stage (hatch → young adult → adult)

| ✓ | Tier | Now | Planned | Stars for one pet at the planned values, egg included | Where |
|---|---|---|---|---|---|
| [ ] | Common | **1, 1, 1 ⚠** | 5, 10, 15 | 40 | `Game.stageSteps` |
| [ ] | Rare | **1, 1, 1 ⚠** | 8, 15, 22 | 55 | `Tier.steps` in `Rarity` |
| [ ] | Legendary | **1, 1, 1 ⚠** | 10, 20, 30 | 70 | `Tier.steps` in `Rarity` |

At most 6 stars a day, the planned values mean:
- about a week per Common pet;
- 9–10 days per Rare pet;
- about 12 days per Legendary pet;
- roughly 4–5 months of perfect days to raise all 18 store pets.

Today, with the testing values, one pet costs 4 stars.

## 4. Which pet comes out of an egg

| ✓ | Setting | Now | Where |
|---|---|---|---|
| [ ] | Odds by tier (Common : Rare : Legendary) | 6 : 3 : 1 | `Tier.weight` |
| [ ] | Rare pets unlock after | 2 adult pets | `Game.rareAfterAdults` |
| [ ] | Legendary pets unlock after | a Rare (or rarer) pet becomes an adult | `Rarity` |
| | Repeats | none: an egg always holds a pet you don't have yet | `Game` |
| [ ] | Each pet's tier | see section 11 | `animations.json` |

## 5. Hidden achievements (free eggs)

| ✓ | Achievement | Needs | Gives | Where |
|---|---|---|---|---|
| [ ] | Streak | 5 days | Ember | `Achievements.streakEggs` |
| [ ] | Streak | 10 days | **nothing yet** (no pet assigned) | `Achievements.streakEggs` |
| [ ] | Project goal achieved with more than this many tasks | 5 | **nothing yet** | `Achievements.projectTasks` |
| [ ] | Every-day repeating task done this many days running | 30 | Moonmoth | `Achievements.dailyRun` |

## 6. Streak

- [ ] **What counts:** a day counts if anything at all is ticked. A day with nothing ticked
  ends the streak, and today stays open until midnight (`Streak`).

## 7. Notifications

| ✓ | Setting | Now | Where |
|---|---|---|---|
| [ ] | Streak reminder time | 15:00, the phone's local time | `Reminders.streakHour` |
| [ ] | When it fires | only with a streak to keep and nothing ticked today | `Reminders` |
| [ ] | On by default? | off; the player turns it on in Settings → Notifications | app settings |

## 8. Sleep, themes and defaults

| ✓ | Setting | Now | Where |
|---|---|---|---|
| [ ] | Daytime pets sleep | 21:00–7:00 | `Sleep.day` |
| [ ] | Nocturnal pets sleep | 9:00–17:00 | `Sleep.nocturnal` |
| [ ] | Which pets are nocturnal | Moonmoth, Starling, Wobbly, Lotl, Lumi, Lune | `animations.json` |
| [ ] | "Pets can sleep" default | off | app settings |
| [ ] | "Switch with the time of day" hours | Light 7:00–19:00, Dark otherwise | `Theme.swift` / `Theme.kt` |
| [ ] | "Switch with the time of day" default | off | app settings |
| [ ] | Default theme | Light | app settings |
| [ ] | Default language | the phone's language (English or Simplified Chinese) | app settings |

## 9. How pets feel (animation timings)

These live in `Hatchery/Views/Pet/PetView.swift` on iOS and `ui/PetMotion.kt` on Android. The
walk sway is in `Items.swift`.

| ✓ | Motion | Now |
|---|---|---|
| [ ] | Blink | about every 4–8 seconds, varying per pet |
| [ ] | Idle bob | up 1 pixel for a fifth of every 1.6 seconds |
| [ ] | Floating pets' hover | 0, −1, −2, −1 pixels, 0.4 s a step |
| [ ] | Petting | 1.3 s happy face, a double hop over 0.8 s (not for floating pets), heart rising over 1.1 s |
| [ ] | Walking | one loop every 7–15 seconds, swaying 8–16% of the pet's width |
| [ ] | Sleeping | a 2.5 s breath; zzz frames 0.5 s each |

## 10. Accounts and sync

| ✓ | Setting | Now | Where |
|---|---|---|---|
| [ ] | Minimum password for email sign-in | 6 characters | `EmailSignIn.minPassword` |
| | Sync looks back an extra | 1 day | `Sync.overlap` |
| | Full re-read of the account | weekly | `Sync.fullEvery` |
| [ ] | Goal colours | 5 | `Goals.colorSlots` |

## 11. Pets: names, descriptions, tiers and flags

- **Names** stay in English in every language.
- **Descriptions** appear on the Feeding card once a pet has hatched.
- **Names are hidden** until a pet is fully grown; it shows as ??? before then.
- **Columns:** "Sleeps by day" means nocturnal. "Floats" means it hovers above the floor.
  "From" is where its egg comes from.

### In the game (20)

| ✓ | Pet | Tier | From | Sleeps by day | Floats | Description (English) | Description (中文) |
|---|---|---|---|---|---|---|---|
| [ ] | Dumpling | Common | store | | | Soft, round, and happiest after a good meal. | 软软圆圆，吃饱了最开心。 |
| [ ] | Cloudlet | Rare | store | | ✓ | Floats just above the floor, carrying its own rainbow. | 总飘在离地一点点的地方，带着自己的彩虹。 |
| [ ] | Pebble | Common | store | | | Small and steady. Never rushes, never gives up. | 小小的，稳稳的。从不着急，也从不放弃。 |
| [ ] | Ember | Common | 5-day streak | | | This pet likes flames! | 这只伙伴喜欢火焰！ |
| [ ] | Sprig | Common | store | | | A little tree that grows a little every day. | 每天都长高一点点的小树。 |
| [ ] | Moonmoth | Common | 30 days of a daily task | ✓ | | Only comes to a home where the owner is consistent. | 只会去主人持之以恒的家。 |
| [ ] | Puddi | Common | store | | | Wobbly, sweet, and impossible to stay cross with. | 软软弹弹，甜甜的，让人生不起气来。 |
| [ ] | Inky | Common | store | | | Writes everything down, then gets ink on its nose. | 什么都记下来，然后鼻尖沾上墨水。 |
| [ ] | Starling | Legendary | store | ✓ | | A wishing star who stays up all night. | 一颗许愿星，整夜都不睡。 |
| [ ] | Duo | Rare | store | | | Two best friends who go everywhere together. | 一对好朋友，走到哪里都形影不离。 |
| [ ] | Wobbly | Rare | store | ✓ | ✓ | Drifts through the night, glowing softly. | 在夜里慢慢漂着，发出柔和的光。 |
| [ ] | Cap | Rare | store | | | A little mushroom that keeps a garden on its head. | 一朵小蘑菇，头上顶着一座小花园。 |
| [ ] | Lotl | Common | store | ✓ | | Always smiling, and wakes up when the stars come out. | 总是笑眯眯的，星星出来时才醒。 |
| [ ] | Pip | Common | store | | | A tiny penguin who waddles to every finished task. | 一只小企鹅，每完成一项任务就摇摇摆摆地跑过去。 |
| [ ] | Toast | Common | store | | | Warm, golden, and best with a little jam. | 暖暖的，金黄色，抹一点果酱最好。 |
| [ ] | Blip | Common | store | | | A cheerful little blob with a sprout on top. | 一个开心的小团子，头顶冒出一棵小芽。 |
| [ ] | Puff | Common | store | | ✓ | A balloon friend who floats along, never popped. | 一只气球伙伴，飘来飘去，从不破。 |
| [ ] | Lumi | Rare | store | ✓ | ✓ | A gentle little ghost with a halo, out at night. | 戴着光环的温柔小幽灵，夜里才出来。 |
| [ ] | Lune | Legendary | store | ✓ | | A ninja bunny who trains under the moon. | 一只在月光下修行的忍者兔。 |
| [ ] | Eggo | Common | store | | | Sunny side up, and always looking on the bright side. | 单面煎的荷包蛋，总是往好的一面看。 |

**Points to consider:**
- **Ember's description** ("This pet likes flames!") reads differently from the others.
- **Moonmoth** is earned by 30 days of a daily task, the hardest achievement, yet is only Common.
- **The two Legendary pets** (Starling, Lune) are both nocturnal.
- **Kid blink frames:** the kids of Starling, Duo, Wobbly, Cap, Lotl, Pip and Toast have a blink
  frame identical to the open one, as drawn. Baby pets of those seven don't visibly blink or
  close their eyes asleep. New art would fix it.
- **Walk frames:** no pet has walk frames yet.

### Archived (3)

No egg holds these any more. Players who already have one keep it.

| ✓ | Pet | Tier | Description (English) | Description (中文) |
|---|---|---|---|---|
| [ ] | Fox | Common | Quick and curious, always first to the door. | 机灵又好奇，总是第一个跑到门口。 |
| [ ] | Frog | Common | Happiest by the water, and fond of a long nap. | 在水边最开心，也爱睡个长长的午觉。 |
| [ ] | Tabby Cat | Common | Naps in the sunniest spot, wherever it is. | 哪里阳光最好，就在哪里打盹。 |

---

## Outside the app (before the App Store)

- [ ] **Version:** raise the marketing version from 0.1 to 1.0.
- [ ] **Store screenshots** at the required iPhone size.
- [ ] **Privacy policy online:** in GitHub → Settings → Pages, publish from `main`, folder `/docs`.
- [ ] **Google sign-in for everyone:** set the Google Cloud OAuth consent screen to *In production*.
- [ ] **Firebase:** switch to the Blaze plan and set a budget alert.
- [ ] **Sign in with Apple key in Firebase**, so deleting an account revokes the Apple sign-in.
- [ ] **App Store Connect:** category, age rating, App Privacy answers, description and keywords,
  support URL, and review notes ("sign-in is optional").
