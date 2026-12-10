import React, { useState } from 'react';
import {
  ActivityIndicator,
  FlatList,
  RefreshControl,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { AdBanner } from '../components/AdBanner';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useNavigation } from '@react-navigation/native';
import { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { PlaceRow } from '../components/PlaceRow';
import { StatePicker } from '../components/StatePicker';
import { usePlaceSearch } from '../hooks/usePlaceSearch';
import { PLACE_TYPE_FILTERS, US_STATES } from '../constants/placeFilters';
import { colors } from '../constants/theme';
import { PlaceTypeFilter, RootStackParamList } from '../types';

export function SearchScreen() {
  const navigation = useNavigation<NativeStackNavigationProp<RootStackParamList>>();
  const [search, setSearch] = useState('');
  const [state, setState] = useState<string | null>(null);
  const [typeFilter, setTypeFilter] = useState<PlaceTypeFilter>('all');
  const [isPickingState, setIsPickingState] = useState(false);
  const { results, isLoading, isRefreshing, isLoadingMore, error, refresh, loadMore } =
    usePlaceSearch(search, state, typeFilter);

  const stateName = US_STATES.find((s) => s.code === state)?.name ?? 'All states';

  return (
    <SafeAreaView style={styles.screen} edges={['top']}>
      <Text style={styles.pageTitle}>Search</Text>

      <TextInput
        style={styles.input}
        placeholder="Search tracks, strips, trails..."
        placeholderTextColor={colors.inactive}
        value={search}
        onChangeText={setSearch}
        autoCorrect={false}
        autoCapitalize="none"
        clearButtonMode="while-editing"
        returnKeyType="search"
      />

      <TouchableOpacity style={styles.stateButton} onPress={() => setIsPickingState(true)}>
        <Text style={[styles.stateText, state !== null && styles.stateChosen]}>{stateName} ▾</Text>
      </TouchableOpacity>

      <View style={styles.toggle}>
        {PLACE_TYPE_FILTERS.map((filter) => {
          const active = filter.key === typeFilter;
          return (
            <TouchableOpacity
              key={filter.key}
              style={[styles.toggleButton, active && styles.toggleActive]}
              onPress={() => setTypeFilter(filter.key)}
            >
              <Text style={[styles.toggleText, active && styles.toggleTextActive]}>
                {filter.label}
              </Text>
            </TouchableOpacity>
          );
        })}
      </View>

      {error !== '' && (
        <TouchableOpacity onPress={refresh}>
          <Text style={styles.error}>{error} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      {isLoading ? (
        <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
      ) : (
        <FlatList
          data={results}
          keyExtractor={(p) => p.id}
          renderItem={({ item }) => (
            <PlaceRow
              place={item}
              onPress={() => navigation.navigate('LocationDetail', { locationId: item.id })}
            />
          )}
          keyboardShouldPersistTaps="handled"
          keyboardDismissMode="on-drag"
          contentContainerStyle={styles.list}
          onEndReached={loadMore}
          onEndReachedThreshold={0.5}
          refreshControl={
            <RefreshControl
              refreshing={isRefreshing}
              onRefresh={refresh}
              tintColor={colors.accent}
              colors={[colors.accent]}
            />
          }
          ListEmptyComponent={
            error === '' ? <Text style={styles.empty}>No places match.</Text> : undefined
          }
          ListFooterComponent={
            <View>
              {isLoadingMore && <ActivityIndicator color={colors.accent} style={styles.footer} />}
              <TouchableOpacity onPress={() => navigation.navigate('SuggestPlace')}>
                <Text style={styles.suggest}>Can't find it? Suggest a place</Text>
              </TouchableOpacity>
            </View>
          }
        />
      )}

      <StatePicker
        visible={isPickingState}
        selected={state}
        onSelect={setState}
        onClose={() => setIsPickingState(false)}
      />
      <AdBanner />
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  pageTitle: { color: colors.text, fontSize: 28, fontWeight: '900', paddingHorizontal: 16, paddingTop: 8 },
  input: {
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    color: colors.text,
    fontSize: 16,
    paddingHorizontal: 14,
    paddingVertical: 12,
    marginHorizontal: 12,
    marginTop: 12,
  },
  stateButton: {
    backgroundColor: colors.card,
    borderRadius: 10,
    paddingHorizontal: 14,
    paddingVertical: 12,
    marginHorizontal: 12,
    marginTop: 8,
  },
  stateText: { color: colors.textMuted, fontSize: 15, fontWeight: '700' },
  stateChosen: { color: colors.accent },
  toggle: {
    flexDirection: 'row',
    backgroundColor: colors.card,
    borderRadius: 10,
    margin: 12,
    marginTop: 8,
    padding: 4,
  },
  toggleButton: { flex: 1, paddingVertical: 10, borderRadius: 8, alignItems: 'center' },
  toggleActive: { backgroundColor: colors.accent },
  toggleText: { color: colors.textMuted, fontSize: 13, fontWeight: '700' },
  toggleTextActive: { color: colors.text },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', paddingHorizontal: 16, paddingBottom: 8 },
  spinner: { marginTop: 48 },
  footer: { marginVertical: 16 },
  list: { paddingBottom: 24, flexGrow: 1 },
  empty: { color: colors.textMuted, fontSize: 15, textAlign: 'center', marginTop: 48 },
  suggest: { color: colors.accent, fontSize: 15, fontWeight: '700', textAlign: 'center', padding: 20 },
});
