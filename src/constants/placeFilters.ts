import { LocationType, PlaceTypeFilter } from '../types';

export const PLACE_SEARCH_PAGE_SIZE = 30;

// The type buttons on the Search screen. Grouped the same way as the badges
// (see the badge_ladders migration). `types: null` means every type.
export const PLACE_TYPE_FILTERS: {
  key: PlaceTypeFilter;
  label: string;
  types: LocationType[] | null;
}[] = [
  { key: 'all', label: 'All', types: null },
  { key: 'road', label: 'Road', types: ['track', 'autocross', 'karting'] },
  {
    key: 'offroad',
    label: 'Off-road',
    types: ['off_road_trail', 'off_road_park', 'rock_crawl', 'overlanding', 'gravel_ride', 'moto_track'],
  },
  { key: 'drag', label: 'Drag', types: ['drag_strip'] },
];

// Two-letter codes, as stored in `locations.state`
export const US_STATES: { code: string; name: string }[] = [
  ['AL', 'Alabama'], ['AK', 'Alaska'], ['AZ', 'Arizona'], ['AR', 'Arkansas'],
  ['CA', 'California'], ['CO', 'Colorado'], ['CT', 'Connecticut'], ['DE', 'Delaware'],
  ['DC', 'District of Columbia'], ['FL', 'Florida'], ['GA', 'Georgia'], ['HI', 'Hawaii'],
  ['ID', 'Idaho'], ['IL', 'Illinois'], ['IN', 'Indiana'], ['IA', 'Iowa'],
  ['KS', 'Kansas'], ['KY', 'Kentucky'], ['LA', 'Louisiana'], ['ME', 'Maine'],
  ['MD', 'Maryland'], ['MA', 'Massachusetts'], ['MI', 'Michigan'], ['MN', 'Minnesota'],
  ['MS', 'Mississippi'], ['MO', 'Missouri'], ['MT', 'Montana'], ['NE', 'Nebraska'],
  ['NV', 'Nevada'], ['NH', 'New Hampshire'], ['NJ', 'New Jersey'], ['NM', 'New Mexico'],
  ['NY', 'New York'], ['NC', 'North Carolina'], ['ND', 'North Dakota'], ['OH', 'Ohio'],
  ['OK', 'Oklahoma'], ['OR', 'Oregon'], ['PA', 'Pennsylvania'], ['RI', 'Rhode Island'],
  ['SC', 'South Carolina'], ['SD', 'South Dakota'], ['TN', 'Tennessee'], ['TX', 'Texas'],
  ['UT', 'Utah'], ['VT', 'Vermont'], ['VA', 'Virginia'], ['WA', 'Washington'],
  ['WV', 'West Virginia'], ['WI', 'Wisconsin'], ['WY', 'Wyoming'],
].map(([code, name]) => ({ code, name }));
