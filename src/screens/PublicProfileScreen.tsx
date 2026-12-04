import React, { useEffect, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  FlatList,
  Image,
  RefreshControl,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import Ionicons from '@expo/vector-icons/Ionicons';
import { format } from 'date-fns';
import { BadgeIcon } from '../components/BadgeIcon';
import { CommentSheet } from '../components/CommentSheet';
import { PostCard } from '../components/PostCard';
import { ReportSheet } from '../components/ReportSheet';
import { confirmBlock } from '../components/confirmBlock';
import { useBlockPerson } from '../hooks/useBlocks';
import { useFriends } from '../hooks/useFriends';
import { useProfile } from '../hooks/useProfile';
import { usePublicProfile } from '../hooks/usePublicProfile';
import {
  BADGE_COLORS,
  DEFAULT_LADDER_META,
  LADDER_META,
  SPECIAL_BADGE_ICON,
  rankColor,
} from '../constants/badges';
import { colors } from '../constants/theme';
import { PersonBadges, PublicProfile, RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'PublicProfile'>;

function BadgeTiles({ badges }: { badges: PersonBadges }) {
  if (badges.total === 0) return <Text style={styles.empty}>No badges yet.</Text>;
  return (
    <View style={styles.tiles}>
      {badges.ladders.map((l) => {
        const meta = LADDER_META[l.ladderSlug] ?? DEFAULT_LADDER_META;
        return (
          <View
            key={l.ladderSlug}
            style={styles.tile}
            accessibilityLabel={`${l.ladderName}, ${l.stepName}, level ${l.tier} of ${l.totalSteps}`}
          >
            <BadgeIcon icon={meta.icon} color={rankColor(l.tier, l.totalSteps)} size={48} />
            <Text style={styles.tileName} numberOfLines={1}>
              {l.ladderName}
            </Text>
            <Text style={styles.tileLevel}>Level {l.tier}</Text>
          </View>
        );
      })}
      {badges.special.map((name) => (
        <View key={name} style={styles.tile} accessibilityLabel={name}>
          <BadgeIcon icon={SPECIAL_BADGE_ICON} color={BADGE_COLORS.gold} size={48} />
          <Text style={styles.tileName} numberOfLines={1}>
            {name}
          </Text>
        </View>
      ))}
    </View>
  );
}

export function PublicProfileScreen({ route, navigation }: Props) {
  const { userId } = route.params;
  const { profile, error: profileError } = useProfile();
  const page = usePublicProfile(userId, profile?.id);
  const friends = useFriends(profile?.id);
  const blockPerson = useBlockPerson(profile?.id);
  const [commentPostId, setCommentPostId] = useState<string | null>(null);
  const [reportPostId, setReportPostId] = useState<string | null>(null);

  const { person } = page;
  const isMe = !!person && person.id === profile?.id;

  useEffect(() => {
    if (person) navigation.setOptions({ title: `@${person.username}` });
  }, [person, navigation]);

  const record = friends.records.find((r) => r.person.id === userId && r.status !== 'declined');
  const busy = friends.busyId === userId;

  async function doBlock(userIdToBlock: string) {
    if (!(await blockPerson(userIdToBlock))) return;
    page.markUnavailable();
    friends.reload(); // the database has removed any friendship or request
  }

  function askToBlock(who: PublicProfile) {
    confirmBlock(who.username, () => doBlock(who.id));
  }

  function confirmRemove() {
    if (!record || !person) return;
    Alert.alert('Remove friend?', `Remove @${person.username} from your friends?`, [
      { text: 'Keep', style: 'cancel' },
      { text: 'Remove', style: 'destructive', onPress: () => friends.remove(record) },
    ]);
  }

  function friendButtons() {
    if (busy) return <ActivityIndicator color={colors.accent} />;
    if (!record) {
      return <Button label="Add friend" onPress={() => friends.sendRequest(userId)} />;
    }
    if (record.status === 'accepted') {
      return <Button label="Friends ✓" quiet onPress={confirmRemove} />;
    }
    if (record.sentByMe) {
      return <Button label="Request sent · Cancel" quiet onPress={() => friends.remove(record)} />;
    }
    return (
      <>
        <Button label="Accept" onPress={() => friends.accept(record)} />
        <Button label="Decline" quiet onPress={() => friends.remove(record)} />
      </>
    );
  }

  const shownError = profileError || page.error || friends.error;

  if (page.status === 'loading' || (page.status === 'error' && !profileError && !page.error)) {
    return (
      <View style={styles.screen}>
        <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
      </View>
    );
  }

  if (page.status === 'error') {
    return (
      <View style={styles.screen}>
        <TouchableOpacity onPress={page.refresh}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      </View>
    );
  }

  if (page.status === 'unavailable' || !person) {
    return (
      <View style={styles.screen}>
        <Text style={styles.unavailable}>This person isn't available.</Text>
      </View>
    );
  }

  const checkins = person.total_checkins;

  const header = (
    <View>
      <View style={styles.identity}>
        {person.avatar_url ? (
          <Image source={{ uri: person.avatar_url }} style={styles.avatar} />
        ) : (
          <View style={[styles.avatar, styles.avatarFallback]}>
            <Text style={styles.initial}>{person.username.charAt(0).toUpperCase()}</Text>
          </View>
        )}
        <Text style={styles.name}>{person.display_name}</Text>
        <Text style={styles.username}>@{person.username}</Text>
        {!!person.bio && <Text style={styles.bio}>{person.bio}</Text>}
        <Text style={styles.stats}>
          {checkins} check-in{checkins === 1 ? '' : 's'} · Joined{' '}
          {format(new Date(person.created_at), 'MMMM yyyy')}
        </Text>

        {!isMe && (
          <View style={styles.buttons}>
            {friendButtons()}
            <TouchableOpacity
              style={styles.more}
              onPress={() =>
                Alert.alert('@' + person.username, undefined, [
                  { text: 'Block', style: 'destructive', onPress: () => askToBlock(person) },
                  { text: 'Cancel', style: 'cancel' },
                ])
              }
              accessibilityLabel="More options"
            >
              <Ionicons name="ellipsis-horizontal" size={22} color={colors.textMuted} />
            </TouchableOpacity>
          </View>
        )}
      </View>

      {shownError !== '' && (
        <TouchableOpacity onPress={page.refresh}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      <View style={styles.section}>
        <Text style={styles.heading}>
          Badges
          {page.badges ? (
            <Text style={styles.headingNote}>{`  ${page.badges.total} earned`}</Text>
          ) : null}
        </Text>
        {page.badges && <BadgeTiles badges={page.badges} />}
      </View>

      <Text style={[styles.heading, styles.postsHeading]}>Check-ins</Text>
    </View>
  );

  return (
    <View style={styles.screen}>
      <FlatList
        data={page.posts}
        keyExtractor={(p) => p.id}
        renderItem={({ item }) => (
          <PostCard
            post={item}
            onToggleLike={page.toggleLike}
            onOpenComments={setCommentPostId}
            onOpenLocation={(locationId) =>
              navigation.navigate('LocationDetail', { locationId })
            }
            onReport={isMe ? undefined : setReportPostId}
            onBlock={isMe ? undefined : doBlock}
          />
        )}
        ListHeaderComponent={header}
        ListEmptyComponent={<Text style={[styles.empty, styles.noPosts]}>No check-ins yet.</Text>}
        ListFooterComponent={
          page.isLoadingMore ? <ActivityIndicator color={colors.accent} style={styles.footer} /> : undefined
        }
        contentContainerStyle={styles.list}
        onEndReached={page.loadMore}
        onEndReachedThreshold={0.5}
        refreshControl={
          <RefreshControl
            refreshing={page.isRefreshing}
            onRefresh={() => {
              page.refresh();
              friends.reload();
            }}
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
      <ReportSheet
        postId={reportPostId}
        profileId={profile?.id}
        onClose={() => setReportPostId(null)}
      />
    </View>
  );
}

function Button({ label, onPress, quiet }: { label: string; onPress: () => void; quiet?: boolean }) {
  return (
    <TouchableOpacity
      style={[styles.button, quiet && styles.buttonQuiet]}
      onPress={onPress}
      accessibilityLabel={label}
    >
      <Text style={[styles.buttonText, quiet && styles.buttonTextQuiet]}>{label}</Text>
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  list: { paddingBottom: 32 },
  spinner: { marginTop: 48 },
  footer: { marginVertical: 16 },
  unavailable: { color: colors.textMuted, fontSize: 16, textAlign: 'center', marginTop: 64 },
  identity: { alignItems: 'center', paddingHorizontal: 24, paddingTop: 16, paddingBottom: 12 },
  avatar: { width: 96, height: 96, borderRadius: 48 },
  avatarFallback: { backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  initial: { color: colors.text, fontSize: 40, fontWeight: '800' },
  name: { color: colors.text, fontSize: 22, fontWeight: '900', marginTop: 10 },
  username: { color: colors.textMuted, fontSize: 14, marginTop: 2 },
  bio: { color: colors.text, fontSize: 15, lineHeight: 21, textAlign: 'center', marginTop: 10 },
  stats: { color: colors.textMuted, fontSize: 13, marginTop: 10 },
  buttons: { flexDirection: 'row', alignItems: 'center', marginTop: 14 },
  button: {
    backgroundColor: colors.accent,
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 8,
    paddingHorizontal: 18,
    paddingVertical: 10,
    marginHorizontal: 4,
  },
  buttonQuiet: { backgroundColor: 'transparent', borderColor: colors.inactive },
  buttonText: { color: colors.text, fontSize: 14, fontWeight: '700' },
  buttonTextQuiet: { color: colors.textMuted },
  more: { paddingHorizontal: 12, paddingVertical: 8 },
  section: { paddingHorizontal: 16, paddingTop: 8 },
  heading: { color: colors.text, fontSize: 18, fontWeight: '800', marginBottom: 10 },
  headingNote: { color: colors.textMuted, fontSize: 13, fontWeight: '600' },
  postsHeading: { paddingHorizontal: 16, marginTop: 16 },
  tiles: { flexDirection: 'row', flexWrap: 'wrap' },
  tile: { width: '25%', alignItems: 'center', marginBottom: 14 },
  tileName: { color: colors.text, fontSize: 11, fontWeight: '700', marginTop: 4, maxWidth: '95%' },
  tileLevel: { color: colors.textMuted, fontSize: 11 },
  empty: { color: colors.textMuted, fontSize: 14 },
  noPosts: { paddingHorizontal: 16 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', padding: 16 },
});
