import { useCallback, useEffect, useRef, useState } from 'react';
import * as ImagePicker from 'expo-image-picker';
import { manipulateAsync, SaveFormat } from 'expo-image-manipulator';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';
import { useFeedStore } from '../store/feedStore';
import {
  AVATAR_WIDTH,
  FEED_PAGE_SIZE,
  MAX_BIO_LENGTH,
  MAX_DISPLAY_NAME_LENGTH,
} from '../constants/theme';
import { MyProfile } from '../types';
import { fetchPostsPage, useDeletePost, useToggleLike } from './useFeed';

const PHOTO_BUCKET = 'post-photos';
// Never ask for '*' on `users`: the private columns are refused
const PROFILE_COLUMNS = 'id, username, display_name, avatar_url, bio, total_checkins, created_at';

// The signed-in person's own profile
export function useMyProfile() {
  const authId = useAuthStore((s) => s.user?.id);
  const [profile, setProfile] = useState<MyProfile | null>(null);
  const [error, setError] = useState('');

  const reload = useCallback(async () => {
    if (!authId) return;
    setError('');
    const { data, error: dbError } = await supabase
      .from('users')
      .select(PROFILE_COLUMNS)
      .eq('auth_id', authId)
      .maybeSingle();
    if (dbError) setError(dbError.message);
    else if (!data) setError('Your profile was not found.');
    else setProfile(data as MyProfile);
  }, [authId]);

  useEffect(() => {
    reload();
  }, [reload]);

  return { profile, error, reload };
}

// Your own check-ins, newest first
export function useMyPosts(profileId: string | undefined) {
  const { myPosts, setMyPosts, appendMyPosts, reloadCount } = useFeedStore();
  const [isLoading, setIsLoading] = useState(true);
  const [isLoadingMore, setIsLoadingMore] = useState(false);
  const [hasMore, setHasMore] = useState(false);
  const [error, setError] = useState('');
  const requestId = useRef(0);

  const reload = useCallback(async () => {
    if (!profileId) return;
    const myRequest = ++requestId.current;
    setError('');
    try {
      const rows = await fetchPostsPage(profileId, 'community', null, undefined, profileId);
      if (myRequest !== requestId.current) return;
      setMyPosts(rows);
      setHasMore(rows.length === FEED_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setError(e?.message ?? 'Could not load your check-ins.');
    } finally {
      if (myRequest === requestId.current) setIsLoading(false);
    }
  }, [profileId, setMyPosts]);

  // Loads at the start, and again after a new check-in or a profile change
  useEffect(() => {
    reload();
  }, [reload, reloadCount]);

  // Signing out removes this screen: do not leave your posts behind
  useEffect(
    () => () => {
      requestId.current++;
      setMyPosts([]);
    },
    [setMyPosts]
  );

  const loadMore = useCallback(async () => {
    if (!profileId || isLoading || isLoadingMore || !hasMore) return;
    const current = useFeedStore.getState().myPosts;
    if (current.length === 0) return;
    const myRequest = requestId.current;
    setIsLoadingMore(true);
    try {
      const last = current[current.length - 1].created_at;
      const rows = await fetchPostsPage(profileId, 'community', last, undefined, profileId);
      if (myRequest !== requestId.current) return;
      appendMyPosts(rows);
      setHasMore(rows.length === FEED_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setError(e?.message ?? 'Could not load more check-ins.');
    } finally {
      setIsLoadingMore(false);
    }
  }, [profileId, isLoading, isLoadingMore, hasMore, appendMyPosts]);

  const toggleLike = useToggleLike(profileId, setError);
  const deletePost = useDeletePost();

  return {
    posts: myPosts,
    isLoading,
    isLoadingMore,
    error,
    reload,
    loadMore,
    toggleLike,
    deletePost,
  };
}

// Choosing a new photo and saving changes on the Edit Profile screen
export function useEditProfile(profileId: string | undefined) {
  const authId = useAuthStore((s) => s.user?.id);
  const requestReload = useFeedStore((s) => s.requestReload);
  const [photoUri, setPhotoUri] = useState<string | null>(null); // new photo, not saved yet
  const [isSaving, setIsSaving] = useState(false);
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
      if (!result.canceled && result.assets.length > 0) setPhotoUri(result.assets[0].uri);
    } catch (e: any) {
      setError(e?.message ?? 'Could not get the photo.');
    }
  }

  // Returns true if saved
  async function save(input: { displayName: string; bio: string }): Promise<boolean> {
    if (isSaving || !profileId || !authId) return false;
    const displayName = input.displayName.trim();
    const bio = input.bio.trim();
    if (displayName === '') {
      setError('Your name cannot be empty.');
      return false;
    }
    if (displayName.length > MAX_DISPLAY_NAME_LENGTH || bio.length > MAX_BIO_LENGTH) {
      setError('Your name or bio is too long.');
      return false;
    }

    setIsSaving(true);
    setError('');
    try {
      const changes: { display_name: string; bio: string | null; avatar_url?: string } = {
        display_name: displayName,
        bio: bio === '' ? null : bio,
      };

      if (photoUri) {
        const small = await manipulateAsync(photoUri, [{ resize: { width: AVATAR_WIDTH } }], {
          compress: 0.8,
          format: SaveFormat.JPEG,
        });
        const bytes = await (await fetch(small.uri)).arrayBuffer();
        // The storage rule only allows your own login-id folder
        const path = `${authId}/avatar-${Date.now()}.jpg`;
        const { error: uploadError } = await supabase.storage
          .from(PHOTO_BUCKET)
          .upload(path, bytes, { contentType: 'image/jpeg' });
        if (uploadError) throw uploadError;
        changes.avatar_url = supabase.storage.from(PHOTO_BUCKET).getPublicUrl(path).data.publicUrl;
      }

      const { data, error: dbError } = await supabase
        .from('users')
        .update(changes)
        .eq('id', profileId)
        .select('id');
      if (dbError) throw dbError;
      if (!data || data.length === 0) throw new Error('Your changes were not saved.');

      requestReload(); // posts show your new name and photo
      return true;
    } catch (e: any) {
      setError(e?.message ?? 'Could not save your profile.');
      return false;
    } finally {
      setIsSaving(false);
    }
  }

  return { photoUri, pickPhoto, save, isSaving, error };
}
