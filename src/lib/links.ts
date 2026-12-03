import { Alert, Linking } from 'react-native';
import { SUPPORT_EMAIL } from '../constants/legal';

export function openWebPage(url: string) {
  Linking.openURL(url).catch(() => Alert.alert('Could not open the page', url));
}

export function emailSupport() {
  // A phone with no mail app set up still needs the address
  Linking.openURL(`mailto:${SUPPORT_EMAIL}`).catch(() => Alert.alert('Contact us', SUPPORT_EMAIL));
}
