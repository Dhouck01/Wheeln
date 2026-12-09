import { LocationType, PlaceReportReason } from '../types';

// Reasons offered when reporting a problem with a place
export const PLACE_REPORT_REASONS: { value: PlaceReportReason; label: string }[] = [
  { value: 'closed', label: 'It is closed' },
  { value: 'wrong_info', label: 'Something is wrong (name, town, website)' },
  { value: 'duplicate', label: 'It is listed twice' },
  { value: 'other', label: 'Something else' },
];

// Kinds of place a person can suggest (matches the database function)
export const SUGGESTABLE_PLACE_TYPES: LocationType[] = [
  'track',
  'autocross',
  'drag_strip',
  'off_road_park',
  'off_road_trail',
  'moto_track',
  'karting',
  'rock_crawl',
  'overlanding',
  'gravel_ride',
];

// These match the database limits
export const MAX_PLACE_NAME_LENGTH = 80;
export const MAX_PLACE_CITY_LENGTH = 60;
export const MAX_PLACE_WEBSITE_LENGTH = 200;
export const MAX_PLACE_NOTE_LENGTH = 300;
