// Brand colors and fixed values. Use these instead of typing colors inline.

export const colors = {
  background: '#0D0D0D',
  card: '#1A1A1A',
  accent: '#FF5A00',
  text: '#FFFFFF',
  textMuted: '#999999',
  inactive: '#666666',
  border: '#2A2A2A',
  error: '#FF4D4D',
} as const;

export const TAB_BAR_HEIGHT = 60;
export const FEED_PAGE_SIZE = 20;
export const RECOMMENDATION_CARD_WIDTH = 250; // width of one card in the Feed's 'Places for you' strip
export const RANKINGS_MIN_CHECKINS = 3; // a place needs this many check-ins to be ranked
export const RANKINGS_LIMIT = 50;
export const CHECKIN_PHOTO_WIDTH = 1080; // check-in photos are shrunk to this width before upload
export const MAX_POST_MESSAGE_LENGTH = 500;
export const MAX_COMMENT_LENGTH = 300; // matches the database limit
export const MAX_TRAILS_PER_CHECKIN = 10; // matches the create_checkin database function
export const MIN_TRAIL_NAME_LENGTH = 2; // matches the database limit
export const MAX_TRAIL_NAME_LENGTH = 60; // matches the database limit
export const TRAIL_SEARCH_MIN_TRAILS = 8; // the trail search box appears when a place has more trails than this
export const PLACE_TRAILS_PREVIEW = 10; // trails shown on a place page before "Show all"
export const MIN_PEOPLE_SEARCH_LENGTH = 2; // letters typed before searching for people
export const MAX_DISPLAY_NAME_LENGTH = 40; // limit set by the app only
export const MAX_BIO_LENGTH = 200; // matches the database limit
export const AVATAR_WIDTH = 400; // profile photos are shrunk to this width before upload
export const TRAIL_STATS_MIN_RIDES = 3; // a trail shows "New" until it has this many rides
