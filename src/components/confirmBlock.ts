import { Alert } from 'react-native';

// The same "are you sure?" wherever someone can be blocked
export function confirmBlock(username: string, onBlock: () => void) {
  Alert.alert(
    `Block @${username}?`,
    'You will not see each other’s check-ins or comments, and any friendship is removed.',
    [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Block', style: 'destructive', onPress: onBlock },
    ]
  );
}
