# Skate Boss — App Store Connect listing (drafts)

Copy each field into App Store Connect. Limits are Apple's; `check_listing.py`
next to this file checks the counts.

## App information

- **Name** (30): Skate Boss
- **Subtitle** (30): Ice time since last sharpening
- **Bundle ID:** com.uppityrabbit.skateboss
- **SKU:** skateboss-ios
- **Primary category:** Sports — **Secondary:** Health & Fitness
- **Content rights:** no third-party content
- **Age rating:** answer "None" throughout
- **Copyright:** 2026 Bruce Schwartz
- **Privacy Policy URL:** https://uppityrabbit.com/skateboss/privacy.html
- **Support URL:** https://uppityrabbit.com/skateboss/support.html

## Promotional text (170)

<!-- field: promo -->
Time to sharpen your skates? See how many hours of hockey you've played since the last time.
<!-- /field -->

## Description (4000)

<!-- field: description -->
How long since you sharpened your skates? Skate Boss counts it in ice time, not days.

Tell it when your skates were last sharpened. It adds up the hockey workouts in Apple Health since then and shows your hours and sessions.

• Nothing to log: it uses the hockey workouts you already record, for example on an Apple Watch
• Just sharpened? Tap a button and the count starts again
• A ring that fills as you get close to your next sharpening
• A history of your sharpenings, with the hollow, your notes and how much ice time each one lasted
• More than one pair? Each has its own ice time and sharpenings
• No account, no ads, no tracking

Skate Boss reads your workouts from Apple Health, with your permission. They stay on your iPhone, and it never changes your Health data.

Only workouts recorded as Hockey are counted. Those from Tape to Tape and Hockey Tracker use their shift times; for others, half the workout is counted as ice time.
<!-- /field -->

## Keywords (100)

Words in the name and subtitle are already indexed, so they aren't repeated.

<!-- field: keywords -->
hockey,skates,blade,sharpen,edge,hollow,rink,player,goalie,workout,tracker,hours,equipment
<!-- /field -->

## App Privacy (the questionnaire)

- **Do you or your third-party partners collect data from this app?** No.
  The app never goes online: workouts are read and added up on the iPhone.
  Must match `skate_boss/PrivacyInfo.xcprivacy`; change both together.

## Screenshots

`Screenshots/`, 1320×2868, in this order: the main screen, sharpening history, All Sessions, and the
main screen in dark mode. From the iPhone 18 Pro Max simulator: a Debug build launched with `-demo`,
which shows sample skates (not in Release builds). Saved without transparency.

## App Review — notes for the reviewer (4000)

<!-- field: reviewnotes -->
Skate Boss shows a hockey player how much ice time they've had since their skates were last sharpened. It adds up the Hockey workouts in Apple Health since a date the user sets. No account or sign-in is needed, and the app makes no network connections.

HEALTHKIT: the app asks to read workouts, and uses them only to show this total on screen. It writes nothing to Health, and no health data leaves the device.

TO TRY IT: without any workouts in Health, the app shows "No hockey workouts found." To add one:
1. In the Health app, find Workouts, tap Add Data, choose Hockey, and set a start and end time in the past few days.
2. Open Skate Boss and allow it to read workouts. If asked how much data to share, choose all recorded data.
3. Tap Pick a Date, choose a day before that workout, and tap Save. The app shows the hours and the number of sessions since then.
<!-- /field -->
