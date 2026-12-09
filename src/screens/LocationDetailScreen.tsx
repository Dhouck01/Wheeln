import React, { useState } from 'react';
import {
  ActivityIndicator,
  FlatList,
  Linking,
  RefreshControl,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import { CommentSheet } from '../components/CommentSheet';
import { PostCard } from '../components/PostCard';
import { PlaceReportSheet } from '../components/PlaceReportSheet';
import { ReportSheet } from '../components/ReportSheet';
import { SaveButton } from '../components/SaveButton';
import { useBlockPerson } from '../hooks/useBlocks';
import { statsLine } from '../components/TrailPicker';
import { useCourses } from '../hooks/useCourses';
import { useLocationDetail } from '../hooks/useLocationDetail';
import { useProfile } from '../hooks/useProfile';
import { LOCATION_TYPE_LABELS } from '../constants/locationTypes';
import { PLACE_TRAILS_PREVIEW, colors } from '../constants/theme';
import { PlaceDetail, RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'LocationDetail'>;

// Only ever opens a normal web page, whatever was typed into the website field
function webAddress(website: string): string {
  const text = website.trim();
  return /^https?:\/\//i.test(text) ? text : `https://${text}`;
}

function Stat({ value, label }: { value: string; label: string }) {
  return (
    <View style={styles.stat}>
      <Text style={styles.statValue}>{value}</Text>
      <Text style={styles.statLabel}>{label}</Text>
    </View>
  );
}

function PlaceHeader({ place, profileId }: { place: PlaceDetail; profileId: string | undefined }) {
  const where = [place.address, place.city, place.state].filter(Boolean).join(', ');
  const count = place.total_checkins;

  return (
    <View style={styles.section}>
      <Text style={styles.name}>{place.name}</Text>
      <Text style={styles.type}>{LOCATION_TYPE_LABELS[place.type]}</Text>
      {where !== '' && <Text style={styles.where}>{where}</Text>}
      {!!place.description && <Text style={styles.description}>{place.description}</Text>}
      {!!place.website && (
        <Text
          style={styles.website}
          numberOfLines={1}
          onPress={() => Linking.openURL(webAddress(place.website!)).catch(() => {})}
        >
          {place.website}
        </Text>
      )}

      <SaveButton locationId={place.id} profileId={profileId} />

      {count === 0 ? (
        <Text style={styles.noStats}>No check-ins yet</Text>
      ) : (
        <View style={styles.stats}>
          <Stat value={`★ ${Number(place.avg_rating).toFixed(1)}`} label="Rating" />
          <Stat value={Number(place.avg_difficulty).toFixed(1)} label="Difficulty" />
          <Stat value={String(count)} label={count === 1 ? 'Check-in' : 'Check-ins'} />
        </View>
      )}
    </View>
  );
}

export function LocationDetailScreen({ route }: Props) {
  const { locationId } = route.params;
  const { profile, error: profileError } = useProfile();
  const {
    place,
    posts,
    isLoading,
    isRefreshing,
    isLoadingMore,
    error,
    refresh,
    loadMore,
    toggleLike,
    deletePost,
  } = useLocationDetail(locationId, profile?.id);
  const trails = useCourses(locationId);
  const [showAllTrails, setShowAllTrails] = useState(false);
  const [commentPostId, setCommentPostId] = useState<string | null>(null);
  const [reportPostId, setReportPostId] = useState<string | null>(null);
  const [isReportingPlace, setIsReportingPlace] = useState(false);
  const blockPerson = useBlockPerson(profile?.id);

  const shownError = profileError || error;

  function reload() {
    refresh();
    trails.reload();
  }

  // The place's numbers and trail stats change, so load them again
  async function handleDelete(postId: string) {
    if (await deletePost(postId)) reload();
  }

  if (!place) {
    return (
      <View style={styles.screen}>
        {shownError !== '' ? (
          <TouchableOpacity onPress={reload}>
            <Text style={styles.error}>{shownError} Tap to retry.</Text>
          </TouchableOpacity>
        ) : (
          <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
        )}
      </View>
    );
  }

  // Busiest first, then by name
  const sortedTrails = [...trails.courses].sort(
    (a, b) => b.total_checkins - a.total_checkins || a.name.localeCompare(b.name)
  );
  const shownTrails = showAllTrails ? sortedTrails : sortedTrails.slice(0, PLACE_TRAILS_PREVIEW);

  const header = (
    <View>
      <PlaceHeader place={place} profileId={profile?.id} />

      {shownError !== '' && (
        <TouchableOpacity onPress={reload}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      <View style={styles.section}>
        <Text style={styles.heading}>Trails</Text>
        {trails.isLoading ? (
          <ActivityIndicator color={colors.accent} />
        ) : trails.error !== '' ? (
          <TouchableOpacity onPress={trails.reload}>
            <Text style={styles.error}>{trails.error} Tap to retry.</Text>
          </TouchableOpacity>
        ) : sortedTrails.length === 0 ? (
          <Text style={styles.empty}>No trails listed here yet.</Text>
        ) : (
          <>
            {shownTrails.map((trail) => (
              <View key={trail.id} style={styles.trail}>
                <Text style={styles.trailName}>{trail.name}</Text>
                <Text style={styles.trailStats}>{statsLine(trail)}</Text>
                {trail.status === 'pending' && (
                  <Text style={styles.pending}>Waiting for approval</Text>
                )}
              </View>
            ))}
            {sortedTrails.length > PLACE_TRAILS_PREVIEW && (
              <TouchableOpacity onPress={() => setShowAllTrails(!showAllTrails)}>
                <Text style={styles.showAll}>
                  {showAllTrails ? 'Show fewer' : `Show all ${sortedTrails.length}`}
                </Text>
              </TouchableOpacity>
            )}
          </>
        )}
      </View>

      <Text style={[styles.heading, styles.postsHeading]}>Recent check-ins</Text>
    </View>
  );

  const footer = (
    <View>
      {isLoadingMore && <ActivityIndicator color={colors.accent} style={styles.footer} />}
      <TouchableOpacity onPress={() => setIsReportingPlace(true)}>
        <Text style={styles.reportPlace}>Report a problem with this place</Text>
      </TouchableOpacity>
    </View>
  );

  return (
    <View style={styles.screen}>
      <FlatList
        data={posts}
        keyExtractor={(p) => p.id}
        renderItem={({ item }) => (
          <PostCard
            post={item}
            onToggleLike={toggleLike}
            onOpenComments={setCommentPostId}
            onDelete={item.user_id === profile?.id ? handleDelete : undefined}
            onReport={item.user_id !== profile?.id ? setReportPostId : undefined}
            onBlock={item.user_id !== profile?.id ? blockPerson : undefined}
          />
        )}
        ListHeaderComponent={header}
        ListEmptyComponent={
          isLoading ? (
            <ActivityIndicator color={colors.accent} />
          ) : (
            <Text style={[styles.empty, styles.noPosts]}>Nobody has checked in here yet.</Text>
          )
        }
        ListFooterComponent={footer}
        contentContainerStyle={styles.list}
        onEndReached={loadMore}
        onEndReachedThreshold={0.5}
        refreshControl={
          <RefreshControl
            refreshing={isRefreshing}
            onRefresh={reload}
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
      <PlaceReportSheet
        visible={isReportingPlace}
        locationId={place.id}
        placeName={place.name}
        profileId={profile?.id}
        onClose={() => setIsReportingPlace(false)}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  list: { paddingBottom: 32 },
  spinner: { marginTop: 48 },
  footer: { marginVertical: 16 },
  section: { paddingHorizontal: 16, paddingTop: 16 },
  name: { color: colors.text, fontSize: 26, fontWeight: '900' },
  type: { color: colors.accent, fontSize: 13, fontWeight: '700', marginTop: 4 },
  where: { color: colors.textMuted, fontSize: 14, marginTop: 4 },
  description: { color: colors.text, fontSize: 15, lineHeight: 21, marginTop: 10 },
  website: { color: colors.accent, fontSize: 14, textDecorationLine: 'underline', marginTop: 8 },
  stats: { flexDirection: 'row', backgroundColor: colors.card, borderRadius: 12, marginTop: 14 },
  stat: { flex: 1, alignItems: 'center', paddingVertical: 14 },
  statValue: { color: colors.text, fontSize: 20, fontWeight: '800' },
  statLabel: { color: colors.textMuted, fontSize: 12, marginTop: 2 },
  noStats: { color: colors.textMuted, fontSize: 15, marginTop: 14 },
  heading: { color: colors.text, fontSize: 18, fontWeight: '800', marginBottom: 8 },
  postsHeading: { paddingHorizontal: 16, marginTop: 20 },
  trail: {
    backgroundColor: colors.card,
    borderRadius: 10,
    paddingHorizontal: 12,
    paddingVertical: 10,
    marginBottom: 6,
  },
  trailName: { color: colors.text, fontSize: 16, fontWeight: '700' },
  trailStats: { color: colors.textMuted, fontSize: 12, marginTop: 2 },
  pending: { color: colors.accent, fontSize: 12, fontWeight: '700', marginTop: 2 },
  showAll: { color: colors.accent, fontSize: 14, fontWeight: '700', paddingVertical: 8 },
  empty: { color: colors.textMuted, fontSize: 14 },
  noPosts: { paddingHorizontal: 16 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', padding: 16 },
  reportPlace: { color: colors.textMuted, fontSize: 13, textAlign: 'center', padding: 20 },
});
