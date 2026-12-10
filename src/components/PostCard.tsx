import React from 'react';
import { Alert, View, Text, Image, TouchableOpacity, StyleSheet } from 'react-native';
import Ionicons from '@expo/vector-icons/Ionicons';
import { formatDistanceToNowStrict } from 'date-fns';
import { BadgeIcon } from './BadgeIcon';
import { RatingStars } from './RatingStars';
import { confirmBlock } from './confirmBlock';
import { useOpenProfile } from '../hooks/useOpenProfile';
import { BADGE_COLORS, SPECIAL_BADGE_ICON } from '../constants/badges';
import { colors } from '../constants/theme';
import { LOCATION_TYPE_LABELS } from '../constants/locationTypes';
import { Post } from '../types';

interface Props {
  post: Post;
  onToggleLike: (postId: string) => void;
  onOpenComments: (postId: string) => void;
  // Left out on the place page, where the name is not a link
  onOpenLocation?: (locationId: string) => void;
  // Given only for your own posts; shows the delete button
  onDelete?: (postId: string) => void;
  // Given only for other people's posts; they show the ⋯ menu
  onReport?: (postId: string) => void;
  onBlock?: (userId: string) => void;
}

// "Sand Mountain, Lone Mountain +2 more", or '' when there are no trails to show
function trailLine(post: Post): string {
  const names = (post.post_courses ?? [])
    .map((t) => t.courses?.name)
    .filter((n): n is string => !!n)
    .sort((a, b) => a.localeCompare(b));
  const extra = names.length - 2;
  return names.slice(0, 2).join(', ') + (extra > 0 ? ` +${extra} more` : '');
}

export function PostCard({
  post,
  onToggleLike,
  onOpenComments,
  onOpenLocation,
  onDelete,
  onReport,
  onBlock,
}: Props) {
  const name = post.users?.username ?? 'unknown';
  const initial = name.charAt(0).toUpperCase();
  const trails = trailLine(post);
  const { openPerson, openMine } = useOpenProfile();
  // Only your own posts carry the delete button
  const openAuthor = () => (onDelete ? openMine() : openPerson(post.user_id));

  function confirmDelete() {
    Alert.alert('Delete this check-in?', 'This cannot be undone. Badges you earned stay.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Delete', style: 'destructive', onPress: () => onDelete?.(post.id) },
    ]);
  }

  function openMenu() {
    Alert.alert('Check-in by @' + name, undefined, [
      { text: 'Report', style: 'destructive', onPress: () => onReport?.(post.id) },
      {
        text: 'Block',
        style: 'destructive',
        onPress: () => confirmBlock(name, () => onBlock?.(post.user_id)),
      },
      { text: 'Cancel', style: 'cancel' },
    ]);
  }

  const isEvent = post.is_event_checkin;

  return (
    <View style={styles.card}>
      <View style={styles.header}>
        <TouchableOpacity onPress={openAuthor} accessibilityLabel={`Open @${name}'s profile`}>
          {post.users?.avatar_url ? (
            <Image source={{ uri: post.users.avatar_url }} style={styles.avatar} />
          ) : (
            <View style={[styles.avatar, styles.avatarFallback]}>
              <Text style={styles.avatarInitial}>{initial}</Text>
            </View>
          )}
        </TouchableOpacity>
        <View style={styles.headerText}>
          <Text style={styles.username} onPress={openAuthor}>
            @{name}
          </Text>
          {isEvent ? (
            <Text style={styles.location} numberOfLines={1}>
              {post.event_name ?? 'Event'}
            </Text>
          ) : (
            <Text
              style={[styles.location, onOpenLocation && post.locations && styles.locationLink]}
              numberOfLines={1}
              onPress={
                onOpenLocation && post.locations
                  ? () => onOpenLocation(post.locations!.id)
                  : undefined
              }
            >
              {post.locations?.name ?? 'Unknown location'}
            </Text>
          )}
          {trails !== '' && (
            <Text style={styles.trails} numberOfLines={2}>
              {trails}
            </Text>
          )}
        </View>
        {isEvent && (
          <View style={styles.typeBadge}>
            <Text style={styles.typeBadgeText}>Event</Text>
          </View>
        )}
        {!isEvent && post.locations && (
          <View style={styles.typeBadge}>
            <Text style={styles.typeBadgeText}>{LOCATION_TYPE_LABELS[post.locations.type]}</Text>
          </View>
        )}
        {onDelete && (
          <TouchableOpacity
            style={styles.delete}
            onPress={confirmDelete}
            accessibilityLabel="Delete check-in"
          >
            <Ionicons name="trash-outline" size={20} color={colors.textMuted} />
          </TouchableOpacity>
        )}
        {onReport && (
          <TouchableOpacity
            style={styles.delete}
            onPress={openMenu}
            accessibilityLabel="More options"
          >
            <Ionicons name="ellipsis-horizontal" size={20} color={colors.textMuted} />
          </TouchableOpacity>
        )}
      </View>

      {isEvent ? (
        <View style={styles.eventPanel}>
          <BadgeIcon icon={SPECIAL_BADGE_ICON} color={BADGE_COLORS.gold} size={84} />
          <Text style={styles.eventName}>{post.event_name ?? 'Event'}</Text>
          <Text style={styles.eventLabel}>Event check-in</Text>
        </View>
      ) : (
        !!post.photo_url && (
          <Image source={{ uri: post.photo_url }} style={styles.photo} resizeMode="cover" />
        )
      )}

      <View style={styles.body}>
        {!isEvent && post.star_rating !== null && post.difficulty_rating !== null && (
          <View style={styles.ratings}>
            <RatingStars label="Rating" value={post.star_rating} />
            <RatingStars label="Difficulty" value={post.difficulty_rating} />
          </View>
        )}

        {!!post.message && <Text style={styles.message}>{post.message}</Text>}

        <View style={styles.actions}>
          <TouchableOpacity
            style={styles.action}
            onPress={() => onToggleLike(post.id)}
            accessibilityLabel={post.liked_by_me ? 'Unlike' : 'Like'}
          >
            <Text style={[styles.actionIcon, post.liked_by_me && styles.liked]}>
              {post.liked_by_me ? '♥' : '♡'}
            </Text>
            <Text style={styles.actionCount}>{post.like_count}</Text>
          </TouchableOpacity>

          <TouchableOpacity
            style={styles.action}
            onPress={() => onOpenComments(post.id)}
            accessibilityLabel="Open comments"
          >
            <Text style={styles.actionIcon}>💬</Text>
            <Text style={styles.actionCount}>{post.comment_count}</Text>
          </TouchableOpacity>

          <Text style={styles.time}>
            {formatDistanceToNowStrict(new Date(post.created_at), { addSuffix: true })}
          </Text>
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    backgroundColor: colors.card,
    borderRadius: 12,
    marginHorizontal: 12,
    marginBottom: 16,
    overflow: 'hidden',
  },
  header: { flexDirection: 'row', alignItems: 'center', padding: 12 },
  avatar: { width: 40, height: 40, borderRadius: 20 },
  avatarFallback: { backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  avatarInitial: { color: colors.text, fontSize: 18, fontWeight: '800' },
  headerText: { flex: 1, marginLeft: 10, marginRight: 8 },
  username: { color: colors.text, fontSize: 15, fontWeight: '700' },
  location: { color: colors.textMuted, fontSize: 13, marginTop: 1 },
  locationLink: { color: colors.text, fontWeight: '700', textDecorationLine: 'underline' },
  trails: { color: colors.accent, fontSize: 12, marginTop: 2 },
  typeBadge: {
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 10,
    paddingHorizontal: 8,
    paddingVertical: 3,
  },
  typeBadgeText: { color: colors.accent, fontSize: 11, fontWeight: '700' },
  // Also used by the ⋯ button
  delete: { paddingLeft: 12, paddingVertical: 8 },
  photo: { width: '100%', aspectRatio: 1, backgroundColor: colors.border },
  eventPanel: {
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 24,
    paddingHorizontal: 16,
    backgroundColor: colors.background,
  },
  eventName: { color: colors.text, fontSize: 20, fontWeight: '900', marginTop: 12, textAlign: 'center' },
  eventLabel: { color: colors.accent, fontSize: 13, fontWeight: '700', marginTop: 4 },
  body: { padding: 12 },
  ratings: { flexDirection: 'row', justifyContent: 'space-between', marginBottom: 8 },
  message: { color: colors.text, fontSize: 15, lineHeight: 21, marginBottom: 10 },
  actions: { flexDirection: 'row', alignItems: 'center' },
  action: { flexDirection: 'row', alignItems: 'center', marginRight: 20, paddingVertical: 4 },
  actionIcon: { color: colors.textMuted, fontSize: 22, marginRight: 6 },
  liked: { color: colors.accent },
  actionCount: { color: colors.text, fontSize: 14, fontWeight: '600' },
  time: { color: colors.inactive, fontSize: 12, marginLeft: 'auto' },
});
