// Shared types. These match the columns in the Supabase database.

export type LocationType =
  | 'track'
  | 'autocross'
  | 'drag_strip'
  | 'off_road_trail'
  | 'off_road_park'
  | 'car_show'
  | 'overlanding'
  | 'karting'
  | 'moto_track'
  | 'gravel_ride'
  | 'rock_crawl'
  | 'cars_and_coffee'
  | 'other';

// A row of the `users` table (only the columns the app reads so far)
export interface UserProfile {
  id: string;
  auth_id: string | null;
  username: string;
  display_name: string;
  avatar_url: string | null;
}

// Your own profile as shown on the Profile tab
export interface MyProfile {
  id: string;
  username: string;
  display_name: string;
  avatar_url: string | null;
  bio: string | null;
  total_checkins: number;
  created_at: string;
}

// The small slice of a user shown on a post or comment
export interface UserSummary {
  id: string;
  username: string;
  display_name: string;
  avatar_url: string | null;
}

// The small slice of a location shown on a post
export interface LocationSummary {
  id: string;
  name: string;
  type: LocationType;
  // Only loaded by place search
  city?: string | null;
  state?: string | null;
}

// A row of the `locations` table, as shown on the place page
export interface PlaceDetail {
  id: string;
  name: string;
  type: LocationType;
  description: string | null;
  address: string | null;
  city: string | null;
  state: string | null;
  website: string | null;
  avg_rating: number;
  avg_difficulty: number;
  total_checkins: number;
}

// A place in the Search results (columns of the `locations` table)
export interface PlaceResult {
  id: string;
  name: string;
  type: LocationType;
  city: string | null;
  state: string | null;
  avg_rating: number;
  total_checkins: number;
}

export type PlaceTypeFilter = 'all' | 'road' | 'offroad' | 'drag';

// A row of the `friends` table, seen from the signed-in person's side
export interface FriendRecord {
  id: string;
  status: 'pending' | 'accepted' | 'declined';
  sentByMe: boolean; // true if you are the requester
  person: UserSummary; // the other person
}

// A row of the `posts` table, joined with its user and location
export interface Post {
  id: string;
  created_at: string;
  user_id: string;
  location_id: string | null;
  // Event check-ins (made by scanning an event QR code) have no photo or ratings
  photo_url: string | null;
  message: string | null;
  star_rating: number | null;
  difficulty_rating: number | null;
  is_event_checkin: boolean;
  event_name: string | null;
  like_count: number;
  comment_count: number;
  users: UserSummary | null;
  // null if the location is missing or not approved (hidden by database rules)
  locations: LocationSummary | null;
  // Trails ridden. `courses` is null if you are not allowed to see that trail
  post_courses: { courses: { name: string } | null }[];
  // Not a database column: filled in by the app for the signed-in user
  liked_by_me: boolean;
}

// A location as shown on the Rankings screen (columns of the `locations` table)
export interface RankedLocation {
  id: string;
  name: string;
  type: LocationType;
  city: string | null;
  state: string | null;
  avg_rating: number;
  avg_difficulty: number;
  total_checkins: number;
  cover_photo_url: string | null;
}

export type RankingKind = 'rating' | 'difficulty' | 'popularity';

// A place suggested for the signed-in person (the database function my_recommendations)
export interface Recommendation {
  id: string;
  name: string;
  type: LocationType;
  city: string | null;
  state: string | null;
  avg_rating: number;
  total_checkins: number;
  matches_type: boolean; // a type they check in at a lot
  matches_state: boolean; // a state they check in at
}

// A row of the `comments` table, joined with its user
export type ReportReason = 'offensive' | 'spam' | 'unsafe' | 'other';

// What is being reported
export interface ReportTarget {
  type: 'post' | 'comment';
  id: string;
}

export interface Comment {
  id: string;
  post_id: string;
  user_id: string;
  message: string;
  created_at: string;
  users: UserSummary | null;
}

export type FeedMode = 'community' | 'friends';

// A row of the `badge_ladders` table
export interface BadgeLadder {
  id: string;
  slug: string;
  name: string;
  sort_order: number;
}

// A row of the `badge_definitions` table (only the columns the app reads)
export interface BadgeDefinition {
  id: string;
  slug: string;
  name: string;
  description: string;
  tier: number | null; // step number on its ladder; null for one-off badges
  threshold_value: number | null; // the number needed to earn it
  ladder_id: string | null; // null for one-off badges like Early Adopter
}

// A row of the `user_badges` table
export interface EarnedBadge {
  badge_id: string;
  earned_at: string;
}

// One step of a ladder, with the date it was earned (null = still locked)
export interface LadderStep {
  id: string;
  name: string;
  description: string;
  tier: number;
  threshold: number;
  earnedAt: string | null;
}

// A ladder with the signed-in person's progress on it
export interface LadderStatus {
  ladder: BadgeLadder;
  steps: LadderStep[]; // every step, lowest first
  value: number; // the person's current number (visits, places, likes, ...)
  current: LadderStep | null; // highest step earned, or null if not started
  next: LadderStep | null; // the next step to earn, or null at the top
}

// A one-off badge that is not on a ladder
export interface SpecialBadge {
  id: string;
  name: string;
  description: string;
  earnedAt: string;
}

// A badge a check-in has just earned, shown in the popup
export interface NewBadge {
  id: string;
  name: string;
  description: string;
  ladderSlug: string | null; // null for one-off badges
  tier: number | null;
  totalSteps: number; // steps on its ladder, used to pick the color
}

// A row of the `courses` table: a trail or course inside a place
export interface Course {
  id: string;
  location_id: string;
  name: string;
  status: 'pending' | 'approved' | 'removed';
  avg_rating: number;
  avg_difficulty: number;
  total_checkins: number;
}

// A trail picked on the Check In screen, with the rider's ratings (0 = not rated yet)
export interface TrailRating {
  courseId: string;
  stars: number;
  difficulty: number;
}

// The screens that sit on top of the tabs
export type RootStackParamList = {
  Tabs: { screen?: 'Feed' | 'Search' | 'CheckIn' | 'Rankings' | 'Profile' } | undefined;
  Badges: undefined;
  Friends: undefined;
  Blocked: undefined;
  EditProfile: undefined;
  DeleteAccount: undefined;
  LocationDetail: { locationId: string };
  PublicProfile: { userId: string };
  SuggestPlace: undefined;
  SavedPlaces: undefined;
  Subscribe: undefined;
  ScanEvent: undefined;
};

// A person's subscription status (matches the database)
export type SubscriptionStatus = 'free' | 'active' | 'cancelled' | 'past_due';

// Why someone reports a problem with a place
export type PlaceReportReason = 'closed' | 'wrong_info' | 'duplicate' | 'other';

// Another person's profile page (only columns any signed-in person may read)
export interface PublicProfile {
  id: string;
  username: string;
  display_name: string;
  avatar_url: string | null;
  bio: string | null;
  total_checkins: number;
  created_at: string;
}

// A person's best step on one badge ladder, for their profile page
export interface PersonLadderBadge {
  ladderSlug: string;
  ladderName: string;
  tier: number; // the highest step they hold
  totalSteps: number; // steps on the ladder, used to pick the color
  stepName: string;
}

// The badges shown on another person's profile page
export interface PersonBadges {
  ladders: PersonLadderBadge[]; // ladders they have started, in ladder order
  special: string[]; // names of one-off badges, like Early Adopter
  total: number; // everything they have earned
}
