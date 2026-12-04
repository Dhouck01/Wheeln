import { useCallback } from 'react';
import { useNavigation } from '@react-navigation/native';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { RootStackParamList } from '../types';

// Ways to open a profile from anywhere in the app. Cards and comments do not
// look up who you are: the caller knows whether the person is you.
export function useOpenProfile() {
  const navigation = useNavigation<NativeStackNavigationProp<RootStackParamList>>();

  // `push` (not `navigate`) so going from one person's page to another's keeps
  // both, and Back returns to the first
  const openPerson = useCallback(
    (userId: string) => navigation.push('PublicProfile', { userId }),
    [navigation]
  );

  // Your own name opens your Profile tab
  const openMine = useCallback(
    () => navigation.navigate('Tabs', { screen: 'Profile' }),
    [navigation]
  );

  return { openPerson, openMine };
}
