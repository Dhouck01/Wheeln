import React from 'react';
import { NavigationContainer } from '@react-navigation/native';
import { createNativeStackNavigator } from '@react-navigation/native-stack';
import { View, ActivityIndicator, StyleSheet } from 'react-native';
import { useAuth } from '../hooks/useAuth';
import { useTerms } from '../hooks/useTerms';
import { TermsScreen } from '../screens/TermsScreen';
import { AuthScreen } from '../screens/AuthScreen';
import { BadgesScreen } from '../screens/BadgesScreen';
import { BlockedScreen } from '../screens/BlockedScreen';
import { DeleteAccountScreen } from '../screens/DeleteAccountScreen';
import { EditProfileScreen } from '../screens/EditProfileScreen';
import { FriendsScreen } from '../screens/FriendsScreen';
import { LocationDetailScreen } from '../screens/LocationDetailScreen';
import { PublicProfileScreen } from '../screens/PublicProfileScreen';
import { SavedPlacesScreen } from '../screens/SavedPlacesScreen';
import { SubscribeScreen } from '../screens/SubscribeScreen';
import { ScanEventScreen } from '../screens/ScanEventScreen';
import { SuggestPlaceScreen } from '../screens/SuggestPlaceScreen';
import { TabNavigator } from './TabNavigator';
import { colors } from '../constants/theme';
import { RootStackParamList } from '../types';

// Screens that open on top of the tab bar (with a Back button) go in this stack
const Stack = createNativeStackNavigator<RootStackParamList>();

export function AppNavigator() {
  const { session, isLoading } = useAuth();
  const terms = useTerms();

  if (isLoading) {
    return (
      <View style={styles.loading}>
        <ActivityIndicator size="large" color="#FF5A00" />
      </View>
    );
  }

  // Signed in but not yet agreed (or still checking)
  if (session && terms.accepted !== true) return <TermsScreen {...terms} />;

  return (
    <NavigationContainer>
      {session ? (
        <Stack.Navigator
          screenOptions={{
            headerStyle: { backgroundColor: colors.card },
            headerTintColor: colors.text,
            headerTitleStyle: { fontWeight: '800' },
            contentStyle: { backgroundColor: colors.background },
          }}
        >
          <Stack.Screen name="Tabs" component={TabNavigator} options={{ headerShown: false }} />
          <Stack.Screen name="Badges" component={BadgesScreen} options={{ title: 'Badges' }} />
          <Stack.Screen name="EditProfile" component={EditProfileScreen} options={{ title: 'Edit profile' }} />
          <Stack.Screen name="DeleteAccount" component={DeleteAccountScreen} options={{ title: 'Delete account' }} />
          <Stack.Screen name="Friends" component={FriendsScreen} options={{ title: 'Friends' }} />
          <Stack.Screen name="Blocked" component={BlockedScreen} options={{ title: 'Blocked people' }} />
          <Stack.Screen name="LocationDetail" component={LocationDetailScreen} options={{ title: 'Place' }} />
          <Stack.Screen name="PublicProfile" component={PublicProfileScreen} options={{ title: 'Profile' }} />
          <Stack.Screen name="SuggestPlace" component={SuggestPlaceScreen} options={{ title: 'Suggest a place' }} />
          <Stack.Screen name="SavedPlaces" component={SavedPlacesScreen} options={{ title: 'Places I want to go' }} />
          <Stack.Screen name="Subscribe" component={SubscribeScreen} options={{ title: 'Remove ads' }} />
          <Stack.Screen name="ScanEvent" component={ScanEventScreen} options={{ title: 'Scan event QR' }} />
        </Stack.Navigator>
      ) : (
        <AuthScreen />
      )}
    </NavigationContainer>
  );
}

const styles = StyleSheet.create({
  loading: {
    flex: 1,
    backgroundColor: '#0D0D0D',
    alignItems: 'center',
    justifyContent: 'center',
  },
});
