# Hoop Finder

Find indoor and outdoor basketball courts anywhere in the world.

## What it does

- **Finds courts automatically.** Type any city or zip code (Detroit, 48226,
  Madrid, Taipei...) or use your location. Courts come from OpenStreetMap
  through the free Overpass API: outdoor courts (`leisure=pitch` +
  `sport=basketball`) and gyms (`leisure=sports_centre` / `sports_hall` with
  basketball).
- **Player-added courts.** Press and hold the map to add a court that's
  missing. These live in Supabase and are merged with the OpenStreetMap
  courts (a player's court wins when both are in the same spot).
- **Court page.** Players here now (from check-ins), real hour-by-hour
  weather and rain from Open-Meteo, and court health tiles built from
  OpenStreetMap tags and player reports. Go now (directions) and Save.
- **When to play.** Dry hours today from the weather forecast. The busy
  forecast is laid out but stays empty until players build up a history of
  check-ins.
- **Report a court.** Broken rim, no nets, bad surface, construction, court
  gone or all good, plus how crowded it is.

## Setup

```
flutter pub get
flutter run
```

Run `supabase/court_reports.sql` once in the Supabase SQL editor to switch
on court reports and the "players here now" count. The app works without it.

## Data and credits

- Courts and map: © OpenStreetMap contributors (ODbL).
- Place search: OpenStreetMap Nominatim. Searches run only when you submit,
  at most one per second, and are cached.
- Court lookups: Overpass API. Areas are cached for a day and large areas
  are skipped until you zoom in.
- Weather: Open-Meteo.com (CC BY 4.0).

## Not built yet

- Busy forecast by hour, day and month (needs weeks of check-ins).
- Photos on reports (needs a storage bucket).
- Lock-screen alerts (needs push notifications).
- Accounts, so only the person who added a court can remove it.
