import React from 'react';
import { ScrollView, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { useSubscription } from '../hooks/useSubscription';
import { SUBSCRIPTION_PRICE_LABEL } from '../constants/ads';
import { colors } from '../constants/theme';

// "Remove ads" screen. The real purchase button arrives once the app stores are
// connected (needs a development build); until then it says Coming soon.
export function SubscribeScreen() {
  const { isPremium, status } = useSubscription();

  return (
    <ScrollView contentContainerStyle={styles.content}>
      {isPremium ? (
        <View>
          <Text style={styles.title}>You are a subscriber</Text>
          <Text style={styles.body}>
            Thank you for supporting Wheeln. You will not see any ads.
            {status === 'cancelled'
              ? ' Your subscription will not renew, and ads come back when the paid period ends.'
              : ''}
            {status === 'past_due'
              ? ' There is a problem with your payment. Update it in your app store settings to keep ads off.'
              : ''}
          </Text>
        </View>
      ) : (
        <View>
          <Text style={styles.title}>Remove ads</Text>
          <Text style={styles.price}>{SUBSCRIPTION_PRICE_LABEL}</Text>
          <Text style={styles.body}>
            Wheeln is free with a small banner ad on some screens and a full-screen ad after every
            5th check-in. Subscribe to remove all of them and support the app.
          </Text>
          <Text style={styles.body}>You can cancel any time in your app store settings.</Text>
          <TouchableOpacity style={styles.button} disabled>
            <Text style={styles.buttonText}>Coming soon</Text>
          </TouchableOpacity>
        </View>
      )}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  content: { padding: 20, backgroundColor: colors.background, flexGrow: 1 },
  title: { color: colors.text, fontSize: 26, fontWeight: '900' },
  price: { color: colors.accent, fontSize: 22, fontWeight: '800', marginTop: 6 },
  body: { color: colors.text, fontSize: 15, lineHeight: 22, marginTop: 14 },
  button: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingVertical: 14,
    alignItems: 'center',
    marginTop: 28,
    opacity: 0.4,
  },
  buttonText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
