-- ============================================================
--  WHEELN — Optional map coordinates, motocross counts as off-road
--
--  1. A place no longer needs latitude and longitude. The imported place
--     list has none. Fill them in before building maps or "near me".
--  2. Motocross tracks (type moto_track) move from the Road badge ladders
--     to the Off-road badge ladders. Badges already earned are kept.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

ALTER TABLE public.locations ALTER COLUMN latitude  DROP NOT NULL;
ALTER TABLE public.locations ALTER COLUMN longitude DROP NOT NULL;

UPDATE public.badge_ladders
SET location_types = array_remove(location_types, 'moto_track'::location_type_enum)
WHERE slug IN ('road_visits', 'road_venues');

UPDATE public.badge_ladders
SET location_types = array_append(location_types, 'moto_track'::location_type_enum)
WHERE slug IN ('offroad_visits', 'offroad_venues')
  AND NOT ('moto_track'::location_type_enum = ANY (location_types));
