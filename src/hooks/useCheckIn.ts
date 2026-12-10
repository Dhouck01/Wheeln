import { useEffect, useState } from 'react';
import * as ImagePicker from 'expo-image-picker';
import { manipulateAsync, SaveFormat } from 'expo-image-manipulator';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';
import { useFeedStore } from '../store/feedStore';
import { CHECKIN_PHOTO_WIDTH, MAX_POST_MESSAGE_LENGTH } from '../constants/theme';
import { fetchBadgesForPost } from './useBadges';
import { LocationSummary, NewBadge, TrailRating } from '../types';

const PHOTO_BUCKET = 'post-photos';

// Search approved places by name. With an empty search, shows the busiest ones.
export function useLocationSearch(search: string) {
  const [results, setResults] = useState<LocationSummary[]>([]);
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    let cancelled = false;
    setIsLoading(true);
    setError('');
    // Wait a moment after typing stops so we do not ask the database on every key
    const timer = setTimeout(async () => {
      // Strip characters that have a special meaning in the search filter
      const cleaned = search.trim().replace(/[%_,()\\]/g, ' ');
      let query = supabase.from('locations').select('id, name, type, city, state').limit(20);
      if (cleaned !== '') query = query.ilike('name', `%${cleaned}%`);
      query = query.order('total_checkins', { ascending: false }).order('name', { ascending: true });
      const { data, error: dbError } = await query;
      if (cancelled) return;
      if (dbError) setError(dbError.message);
      else setResults((data ?? []) as LocationSummary[]);
      setIsLoading(false);
    }, 250);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [search]);

  return { results, isLoading, error };
}

export interface PickedPhoto {
  uri: string;
}

// Everything the Check In screen needs: choose a photo, then post
export function useCheckIn(profileId: string | undefined) {
  const authId = useAuthStore((s) => s.user?.id);
  const requestReload = useFeedStore((s) => s.requestReload);
  const [photo, setPhoto] = useState<PickedPhoto | null>(null);
  const [isPosting, setIsPosting] = useState(false);
  const [error, setError] = useState('');

  async function pickPhoto(source: 'camera' | 'library') {
    setError('');
    try {
      const permission =
        source === 'camera'
          ? await ImagePicker.requestCameraPermissionsAsync()
          : await ImagePicker.requestMediaLibraryPermissionsAsync();
      if (!permission.granted) {
        setError(
          source === 'camera'
            ? 'Camera access is off. Turn it on in your phone settings.'
            : 'Photo access is off. Turn it on in your phone settings.'
        );
        return;
      }
      const options: ImagePicker.ImagePickerOptions = {
        mediaTypes: ['images'],
        allowsEditing: true,
        aspect: [1, 1],
        quality: 1,
      };
      const result =
        source === 'camera'
          ? await ImagePicker.launchCameraAsync(options)
          : await ImagePicker.launchImageLibraryAsync(options);
      if (!result.canceled && result.assets.length > 0) {
        setPhoto({ uri: result.assets[0].uri });
      }
    } catch (e: any) {
      setError(e?.message ?? 'Could not get the photo.');
    }
  }

  function clearPhoto() {
    setPhoto(null);
  }

  // Returns null if nothing was saved. When saved, returns the badges the
  // check-in earned (often an empty list).
  async function submit(input: {
    location: LocationSummary | null;
    message: string;
    stars: number;
    difficulty: number;
    trails: TrailRating[];
  }): Promise<NewBadge[] | null> {
    if (isPosting) return null;
    if (!profileId || !authId) {
      setError('Your profile has not loaded yet. Try again in a moment.');
      return null;
    }
    if (!input.location) {
      setError('Pick a place first.');
      return null;
    }
    if (!photo) {
      setError('Add a photo first.');
      return null;
    }
    if (input.stars < 1 || input.difficulty < 1) {
      setError('Rate both how much you liked it and how hard it was.');
      return null;
    }
    if (input.trails.some((t) => t.stars < 1 || t.difficulty < 1)) {
      setError('Give each ticked trail both stars and difficulty, or untick it.');
      return null;
    }
    const message = input.message.trim();
    if (message.length > MAX_POST_MESSAGE_LENGTH) {
      setError(`Keep your message under ${MAX_POST_MESSAGE_LENGTH} characters.`);
      return null;
    }

    setIsPosting(true);
    setError('');
    try {
      // 0. One check-in per place per day. Ask first, so a refused check-in does
      // not leave an uploaded photo behind (the database enforces it too).
      const { data: already } = await supabase.rpc('checked_in_today', {
        p_location_id: input.location.id,
      });
      if (already === true) {
        throw new Error('You already checked in here today. Come back tomorrow!');
      }

      // 1. Shrink the photo so it uploads fast and does not eat storage
      const small = await manipulateAsync(photo.uri, [{ resize: { width: CHECKIN_PHOTO_WIDTH } }], {
        compress: 0.8,
        format: SaveFormat.JPEG,
      });
      const response = await fetch(small.uri);
      const bytes = await response.arrayBuffer();

      // 2. Upload into a folder named with the login id (the storage rule requires it)
      const path = `${authId}/${Date.now()}.jpg`;
      const { error: uploadError } = await supabase.storage
        .from(PHOTO_BUCKET)
        .upload(path, bytes, { contentType: 'image/jpeg' });
      if (uploadError) throw uploadError;
      const { data: urlData } = supabase.storage.from(PHOTO_BUCKET).getPublicUrl(path);

      // 3. Save the post and its trails together (all or nothing). The database
      // works out who is posting from the login.
      const { data: postId, error: postError } = await supabase.rpc('create_checkin', {
        p_location_id: input.location.id,
        p_photo_url: urlData.publicUrl,
        p_message: message,
        p_star_rating: input.stars,
        p_difficulty_rating: input.difficulty,
        p_trails: input.trails.map((t) => ({
          course_id: t.courseId,
          star_rating: t.stars,
          difficulty_rating: t.difficulty,
        })),
      });
      if (postError) {
        // The database's wording for a trail it will not accept is not readable
        if (postError.message.includes('row-level security') && input.trails.length > 0) {
          throw new Error('One of those trails cannot be added to this check-in. Untick it and try again.');
        }
        throw postError;
      }

      // 4. See what it earned (never fails the check-in)
      const badges = await fetchBadgesForPost(postId as string);

      setPhoto(null);
      requestReload(); // the Feed reloads so the new post shows at the top
      return badges;
    } catch (e: any) {
      setError(e?.message ?? 'Could not post your check-in. Try again.');
      return null;
    } finally {
      setIsPosting(false);
    }
  }

  return { photo, pickPhoto, clearPhoto, submit, isPosting, error, setError };
}
