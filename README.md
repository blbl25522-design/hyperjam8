# Hyper Jam: 8 Players + Arabic

Two separate, independent mods for **Hyper Jam** (Steam, PC):

| Mod | What it does | Download |
|---|---|---|
| **HyperJam8** | 8 local players instead of 4 (controllers + keyboard), more loot and a bigger sudden-death ring when more than 4 play | `HyperJam8-v1.4.2.zip` (Releases) |
| **HyperJamArabic** | Full Arabic translation: menus, modes, rules, perks, settings, headings | `HyperJamArabic-v1.0.0.zip` (Releases) |

Install one or both, in any order. Each has its own `install.bat` / `uninstall.bat`.

## Screenshots / صور

**8 players in one arena / 8 لاعبين في ساحة واحدة**

![8 players in the Subway arena](docs/img/8players-arena.png)

| 8-player character select / اختيار 8 لاعبين | 4v4 Takedown / فريقان 4 ضد 4 |
|---|---|
| ![8 players character select](docs/img/8players-select.png) | ![4v4 teams](docs/img/4v4-teams.png) |

**End-of-match stats for 8 players / إحصائيات نهاية المباراة لـ 8 لاعبين**

![8-player match stats](docs/img/8players-stats.png)

**HyperJamArabic / التعريب**

| القائمة الرئيسية | اختيار اللاعبين | القدرات |
|---|---|---|
| ![Arabic main menu](docs/img/arabic-menu.png) | ![Arabic player select](docs/img/arabic-select.png) | ![Arabic perks](docs/img/arabic-perks.png) |

---

## بالعربي

مودان منفصلان للعبة **Hyper Jam**:

- **HyperJam8**: يرفع عدد اللاعبين المحليين من 4 إلى 8 (أيادي تحكم + كيبورد). وكلما زاد عدد اللاعبين عن 4 تزيد الأسلحة، وتظهر علب الصحة أسرع، وتكبر دائرة الموت المفاجئ.
  لكل لاعب لون خاص به لا يتكرر (حتى لو اختار لاعبان نفس الشخصية)، وبطاقات اختيار الشخصيات متباعدة بلا تداخل.
- **HyperJamArabic**: تعريب كامل للقوائم والأنماط والقواعد والقدرات والإعدادات والعناوين.

ثبّت أي واحد منهما أو الاثنين معًا، وبأي ترتيب. لكل مود ملف `install.bat` للتثبيت و`uninstall.bat` للحذف.

### التثبيت
1. أغلق اللعبة.
2. فك ضغط الملف، ثم شغّل `install.bat`، فيجد المثبّت مجلد اللعبة في Steam تلقائيًا.
3. شغّل اللعبة من Steam.

إذا لم يجد المثبّت اللعبة، شغّله بهذا الأمر:
`powershell -ExecutionPolicy Bypass -File install.ps1 -GamePath "D:\SteamLibrary\steamapps\common\Hyper Jam"`

### ملاحظات مهمة لمود 8 لاعبين
- أغلق برامج تحويل الأيادي مثل PadSwitch وDS4Windows وreWASD أثناء اللعب، لأنها تنشئ يدًا وهمية مكررة فيتحكم كل لاعب بأكثر من شخصية.
- أيادي Xbox وأيادي PlayStation تعمل مباشرة دون أي برنامج.
- يمكن تغيير الإعدادات من ملف `HJ8.ini` بجانب `HyperJamSteam.exe`:

  | الإعداد | الوظيفة |
  |---|---|
  | `MaxPlayers` | عدد اللاعبين |
  | `VirtualPads` | التعامل مع الأيادي الوهمية |
  | `ScaleLoot` | زيادة الأسلحة والصحة |
  | `ScaleRing` | تكبير دائرة الموت المفاجئ |

### ألوان اللاعبين (من الإصدار 1.2.0)
- أول لاعب على كل شخصية يأخذ لونها الأصلي (فانس برتقالي، غوست وردي، ماكس بنفسجي، يوكي أزرق).
- من يختار شخصية مكررة يأخذ لونًا جديدًا بالترتيب: أحمر، أخضر، أبيض، سماوي.
- اللون نفسه يظهر في بطاقة الاختيار، وحول الشخصية في المباراة، وفي أشرطة النقاط، ولوحة نتائج الجولة، وشاشة اختيار القدرات.
- في أنماط الفرق تبقى ألوان الفرق كما هي في اللعبة.
- من الإصدار 1.3.0: الألوان تبقى ثابتة في كل الجولات وعند إعادة المباراة، وليزر الضربة الجوية للاعب الميت وعلامته وانفجاره بلون اللاعب، وخط اسم اللاعب في شاشة القدرات بلونه، واسم اللاعب التالي لا يخرج من إطاره، وبطاقات نهاية المباراة لا تتداخل وكل بطاقة بلون لاعبها.
- من الإصدار 1.4.0: كل لاعب يختار لونه في شاشة اختيار اللاعبين بـ LB/RB (أو Q/E بالكيبورد) ولا يتكرر لون. وفي شاشة اختيار الفرق (الإقصاء والإسقاط) اضغط RT (أو T) لـ 4 فرق 2ضد2ضد2ضد2: انتقل بين الفرق بالأعلى/الأسفل، وX للتوزيع العشوائي، وRT مرة ثانية يرجع لفريقين. كل فريق يبدأ في زاوية من الساحة.
- من الإصدار 1.4.1: الألوان صارت 8 ألوان مختلفة بوضوح: برتقالي، أصفر، أخضر، أزرق، بنفسجي، وردي فاتح، أحمر، أبيض. حذفنا الليموني والسماوي، والوردي الغامق صار وردي فاتح عشان ما يشبه الأحمر والبنفسجي.
- من الإصدار 1.4.2: بطاقات القدرات بين الجولات تظهر كلها داخل الشاشة (اللعبة تعرض بطاقة لكل لاعب، ومع 8 لاعبين كانت تطلع برا الشاشة).

### كيف يزيد اللوت والمساحة مع عدد اللاعبين (أكثر من 4)
- **الأسلحة**: منحنى سرعة ظهور الأسلحة يتمدد بنسبة عدد اللاعبين ÷ 4، فيبقى عدد أكبر من الأسلحة في الساحة.
- **علب الصحة**: مدة ظهورها تقل بنسبة 4 ÷ عدد اللاعبين. مع 8 لاعبين تصبح 12.5–22.5 ثانية بدل 25–45.
- **دائرة الموت المفاجئ**: نصف قطرها يكبر بنسبة √(عدد اللاعبين ÷ 4)، فيبقى لكل لاعب نفس المساحة التي كانت له في مباراة من 4 لاعبين.
- **حجم الساحات**: لا يتغير، لأن خرائط اللعبة مجسمات ثابتة لا يمكن توسيعها، فتكبير الدائرة هو البديل.

### التعريب لا يحتوي على ملفات من اللعبة
المثبّت يبني ملف التعريب `HyperJam-WindowsNoEditor_AR_P.pak` على جهازك من ملفات لعبتك الأصلية، باستخدام الترجمة العربية وصور العناوين العربية والخط المرفقة مع المود. لا يُنشر أي ملف من ملفات اللعبة.

---

## English

### Install
1. Close the game.
2. Unzip, then run `install.bat`. It finds the Steam game folder automatically.
3. Start the game from Steam.

`uninstall.bat` removes the mod. The two mods share UE4SS; it is removed only when neither mod is installed.

### HyperJam8 notes
- Close controller remappers (PadSwitch, DS4Windows, reWASD) while playing. Their virtual pad duplicates a real one, so one controller drives several players.
- Xbox and PlayStation pads work natively.
- `HJ8.ini` next to `HyperJamSteam.exe` has these settings:
  - `MaxPlayers` (4–8)
  - `VirtualPads=auto|on|off`
  - `ScaleLoot=1|0`
  - `ScaleRing=1|0`

What scales when more than 4 play, with N = number of players:

| What | How it scales | 8 players vs vanilla |
|---|---|---|
| Weapons | The spawn-delay curve (weapons already in play → delay) is stretched by N/4 | — |
| Health packs | Spawner cooldowns × 4/N | 12.5–22.5 s instead of 25–45 s |
| Sudden-death ring | Its radius follows `initialRadius / (1 + speed × t)`; `initialRadius` × √(N/4) keeps the same space per player | — |

The arenas themselves are fixed 3D levels and are not resized.

**Player colours (v1.2.0).** Every player gets a colour no one else has, even when several pick the same character. The first player on each character keeps its own colour (Vance orange, Ghost pink, Max purple, Yuki blue). Duplicates get red, green, white, then cyan. The same colour is used on the select card, around the character, on the score bars, the round scoreboard and the perk screen. Team modes keep the game's team colours. The 8 character-select cards are spaced out so they no longer overlap.

**v1.3.0.** Colours now stay the same in every round and after a rematch (before, they reset after round 1). A dead player's airstrike laser, target marker and explosion use that player's colour. The perk screen underline uses the player's colour and long next-player names fit their box. The match-end stats cards no longer overlap and each card is tinted with its player's colour.

**v1.4.0.** Colour picker: on the character select screen each player cycles their colour with LB/RB (Q/E on keyboard); colours already taken are skipped. Four teams: on the team select screen (Elimination and Takedown) press RT (T on keyboard) to switch to 4 teams (2v2v2v2). Move between teams with up/down, X shuffles, RT again goes back to 2 teams. Each team starts in its own corner; the round scoreboard is scaled to fit 4 teams and the small 2-team score bar is hidden.

**v1.4.1.** Clearer colours: the picker now has 8 colours that are easy to tell apart (orange, yellow, green, blue, purple, light pink, red, white). Lime and cyan are gone, and the Ghost's magenta is replaced by light pink so it no longer looks like red or purple.

**v1.4.2.** The perk cards between rounds now fit on screen. The game shows one card per player and spaces them for 4 players, so with 8 players the row ran off both sides; the row is now scaled to fit.

### HyperJamArabic notes
- **No game files are distributed.** The installer builds `HyperJam-WindowsNoEditor_AR_P.pak` on your PC from your own game's English localization and heading textures. It replaces them with the Arabic translation (`data/ar.tsv`), our own Arabic heading pictures (`data/heads`) and Noto Sans Arabic (SIL OFL).
- A small UE4SS Lua mod forces full text shaping and undoes the game's letter spacing, so Arabic letters join correctly.
- Tested with the Steam version of Hyper Jam (UE 4.22, May 2024 pak).

### Build from source
- **Native part** (`xinput1_3.dll`): `src/native/build.sh` (zig cc).
- **Lua mods**: `HyperJam8/Win64/ue4ss/Mods/HyperJam8/Scripts/main.lua` and `HyperJamArabic/Win64/ue4ss/Mods/HyperJamArabic/Scripts/main.lua`.
- **Arabic pak builder**: `HyperJamArabic/builder/ArabicBuilder.cs`, compiled at install time by PowerShell's `Add-Type`. Its output is byte-identical to the Python reference tools in `src/tools`.

### Credits
- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) (MIT) – Lua scripting for Unreal Engine games.
- [Noto Sans Arabic](https://fonts.google.com/noto) (SIL Open Font License 1.1).
- Built with the help of AI (Claude).
- Hyper Jam is © Bit Dragon. This is an unofficial fan mod, not affiliated with the developers. You need your own copy of the game.
