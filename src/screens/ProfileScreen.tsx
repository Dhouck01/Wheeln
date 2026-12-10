import React, { useCallback, useState } from 'react';
import {
  ActivityIndicator,
  FlatList,
  Image,
  RefreshControl,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useFocusEffect, useNavigation } from '@react-navigation/native';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import Ionicons from '@expo/vector-icons/Ionicons';
import { format } from 'date-fns';
import { CommentSheet } from '../components/CommentSheet';
import { PostCard } from '../components/PostCard';
import { useAuth } from '../hooks/useAuth';
import { useBadgeCount } from '../hooks/useBadges';
import { useFriendRequestCount } from '../hooks/useFriends';
import { useMyPosts, useMyProfile } from '../hooks/useMyProfile';
import { useSavedPlaces } from '../hooks/useSavedPlaces';
import { useSubscription } from '../hooks/useSubscription';
import { SUBSCRIPTION_PRICE_LABEL } from '../constants/ads';
import { colors } from '../constants/theme';
import { PRIVACY_URL, TERMS_URL } from '../constants/legal';
import { emailSupport, openWebPage } from '../lib/links';
import { RootStackParamList } from '../types';

const LINKS = [
  { label: 'Terms of Use', icon: 'document-text', open: () => openWebPage(TERMS_URL) },
  { label: 'Privacy Policy', icon: 'lock-closed', open: () => openWebPage(PRIVACY_URL) },
  { label: 'Contact us', icon: 'mail', open: emailSupport },
] as const;

export function ProfileScreen() {
  const { signOut } = useAuth();
  const navigation = useNavigation<NativeStackNavigationProp<RootStackParamList>>();
  const { profile, error: profileError, reload: reloadProfile } = useMyProfile();
  const {
    posts,
    isLoading,
    isLoadingMore,
    error: postsError,
    reload: reloadPosts,
    loadMore,
    toggleLike,
    deletePost,
  } = useMyPosts(profile?.id);
  const { count: badgeCount, reload: reloadBadges } = useBadgeCount();
  const requestCount = useFriendRequestCount(profile?.id);
  const { count: savedCount } = useSavedPlaces(profile?.id);
  const { isPremium, reload: reloadSubscription } = useSubscription();
  const [commentPostId, setCommentPostId] = useState<string | null>(null);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [isSigningOut, setIsSigningOut] = useState(false);
  const [signOutError, setSignOutError] = useState('');

  // Refresh the numbers whenever this tab is shown (after a check-in or an edit)
  useFocusEffect(
    useCallback(() => {
      reloadProfile();
      reloadBadges();
      reloadSubscription();
    }, [reloadProfile, reloadBadges, reloadSubscription])
  );

  async function handleRefresh() {
    setIsRefreshing(true);
    await Promise.all([reloadProfile(), reloadPosts(), reloadBadges()]);
    setIsRefreshing(false);
  }

  async function handleDelete(postId: string) {
    if (await deletePost(postId)) reloadProfile(); // the check-in count goes down
  }

  async function handleSignOut() {
    setSignOutError('');
    setIsSigningOut(true);
    try {
      await signOut();
    } catch (e: any) {
      setSignOutError(e?.message ?? 'Could not sign out.');
      setIsSigningOut(false);
    }
  }

  const shownError = signOutError || profileError || postsError;
  const checkins = profile?.total_checkins ?? 0;

  const header = (
    <View>
      {profile && (
        <View style={styles.identity}>
          {profile.avatar_url ? (
            <Image source={{ uri: profile.avatar_url }} style={styles.avatar} />
          ) : (
            <View style={[styles.avatar, styles.avatarFallback]}>
              <Text style={styles.initial}>{profile.username.charAt(0).toUpperCase()}</Text>
            </View>
          )}
          <Text style={styles.name}>{profile.display_name}</Text>
          <Text style={styles.username}>@{profile.username}</Text>
          {!!profile.bio && <Text style={styles.bio}>{profile.bio}</Text>}
          <Text style={styles.stats}>
            {checkins} check-in{checkins === 1 ? '' : 's'} · Joined{' '}
            {format(new Date(profile.created_at), 'MMMM yyyy')}
          </Text>
          <TouchableOpacity
            style={styles.editButton}
            onPress={() => navigation.navigate('EditProfile')}
          >
            <Text style={styles.editText}>Edit profile</Text>
          </TouchableOpacity>
        </View>
      )}

      <TouchableOpacity
        style={styles.row}
        onPress={() => navigation.navigate('Friends')}
        accessibilityLabel="Open friends"
      >
        <Ionicons name="people" size={22} color={colors.accent} />
        <Text style={styles.rowLabel}>Friends</Text>
        <Text style={styles.requests}>
          {requestCount === 0 ? '' : `${requestCount} request${requestCount === 1 ? '' : 's'}`}
        </Text>
        <Text style={styles.chevron}>›</Text>
      </TouchableOpacity>

      <TouchableOpacity
        style={styles.row}
        onPress={() => navigation.navigate('Badges')}
        accessibilityLabel="Open badges"
      >
        <Ionicons name="ribbon" size={22} color={colors.accent} />
        <Text style={styles.rowLabel}>Badges</Text>
        <Text style={styles.rowDetail}>{badgeCount === null ? '' : `${badgeCount} earned`}</Text>
        <Text style={styles.chevron}>›</Text>
      </TouchableOpacity>

      <TouchableOpacity
        style={styles.row}
        onPress={() => navigation.navigate('SavedPlaces')}
        accessibilityLabel="Open places I want to go"
      >
        <Ionicons name="bookmark" size={22} color={colors.accent} />
        <Text style={styles.rowLabel}>Places I want to go</Text>
        <Text style={styles.rowDetail}>{savedCount === null ? '' : `${savedCount} saved`}</Text>
        <Text style={styles.chevron}>›</Text>
      </TouchableOpacity>

      <TouchableOpacity
        style={styles.row}
        onPress={() => navigation.navigate('Subscribe')}
        accessibilityLabel="Remove ads"
      >
        <Ionicons name="star" size={22} color={colors.accent} />
        <Text style={styles.rowLabel}>Remove ads</Text>
        <Text style={styles.rowDetail}>{isPremium ? 'Subscribed' : SUBSCRIPTION_PRICE_LABEL}</Text>
        <Text style={styles.chevron}>›</Text>
      </TouchableOpacity>

      <TouchableOpacity
        style={styles.row}
        onPress={() => navigation.navigate('Blocked')}
        accessibilityLabel="Open blocked people"
      >
        <Ionicons name="ban" size={22} color={colors.accent} />
        <Text style={styles.rowLabel}>Blocked people</Text>
        <Text style={styles.chevron}>›</Text>
      </TouchableOpacity>

      {LINKS.map((link) => (
        <TouchableOpacity key={link.label} style={styles.row} onPress={link.open}>
          <Ionicons name={link.icon} size={22} color={colors.accent} />
          <Text style={styles.rowLabel}>{link.label}</Text>
          <Text style={styles.chevron}>›</Text>
        </TouchableOpacity>
      ))}

      <TouchableOpacity style={styles.signOut} onPress={handleSignOut} disabled={isSigningOut}>
        {isSigningOut ? (
          <ActivityIndicator color={colors.textMuted} />
        ) : (
          <Text style={styles.signOutText}>Sign Out</Text>
        )}
      </TouchableOpacity>

      {shownError !== '' && (
        <TouchableOpacity onPress={handleRefresh}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      <Text style={styles.heading}>Your check-ins</Text>
    </View>
  );

  return (
    <SafeAreaView style={styles.screen} edges={['top']}>
      <FlatList
        data={posts}
        keyExtractor={(p) => p.id}
        renderItem={({ item }) => (
          <PostCard
            post={item}
            onToggleLike={toggleLike}
            onDelete={handleDelete}
            onOpenComments={setCommentPostId}
            onOpenLocation={(locationId) => navigation.navigate('LocationDetail', { locationId })}
          />
        )}
        ListHeaderComponent={header}
        ListEmptyComponent={
          isLoading ? (
            // Without a profile there is nothing to wait for if it failed
            profileError === '' ? <ActivityIndicator color={colors.accent} /> : undefined
          ) : postsError === '' ? (
            <Text style={styles.empty}>You have not checked in anywhere yet.</Text>
          ) : undefined
        }
        ListFooterComponent={
          isLoadingMore ? <ActivityIndicator color={colors.accent} style={styles.footer} /> : undefined
        }
        contentContainerStyle={styles.list}
        onEndReached={loadMore}
        onEndReachedThreshold={0.5}
        refreshControl={
          <RefreshControl
            refreshing={isRefreshing}
            onRefresh={handleRefresh}
            tintColor={colors.accent}
            colors={[colors.accent]}
          />
        }
      />

      <CommentSheet
        postId={commentPostId}
        profileId={profile?.id}
        onClose={() => setCommentPostId(null)}
      />
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  list: { paddingTop: 8, paddingBottom: 24 },
  identity: { alignItems: 'center', paddingHorizontal: 24, paddingTop: 12, paddingBottom: 16 },
  avatar: { width: 96, height: 96, borderRadius: 48 },
  avatarFallback: { backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  initial: { color: colors.text, fontSize: 40, fontWeight: '800' },
  name: { color: colors.text, fontSize: 22, fontWeight: '900', marginTop: 10 },
  username: { color: colors.textMuted, fontSize: 14, marginTop: 2 },
  bio: { color: colors.text, fontSize: 15, lineHeight: 21, textAlign: 'center', marginTop: 10 },
  stats: { color: colors.textMuted, fontSize: 13, marginTop: 10 },
  editButton: {
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 8,
    paddingHorizontal: 20,
    paddingVertical: 9,
    marginTop: 12,
  },
  editText: { color: colors.accent, fontSize: 14, fontWeight: '700' },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.card,
    borderRadius: 12,
    paddingVertical: 14,
    paddingHorizontal: 16,
    marginHorizontal: 12,
    marginBottom: 8,
  },
  rowLabel: { color: colors.text, fontSize: 16, fontWeight: '700', marginLeft: 12, flex: 1 },
  rowDetail: { color: colors.textMuted, fontSize: 14 },
  requests: { color: colors.accent, fontSize: 14, fontWeight: '700' },
  chevron: { color: colors.inactive, fontSize: 24, marginLeft: 8 },
  signOut: { alignSelf: 'center', paddingHorizontal: 24, paddingVertical: 10 },
  signOutText: { color: colors.textMuted, fontSize: 14, fontWeight: '700' },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', paddingHorizontal: 16, paddingTop: 8 },
  heading: {
    color: colors.text,
    fontSize: 18,
    fontWeight: '800',
    paddingHorizontal: 16,
    marginTop: 12,
    marginBottom: 10,
  },
  empty: { color: colors.textMuted, fontSize: 14, paddingHorizontal: 16 },
  footer: { marginVertical: 16 },
});
