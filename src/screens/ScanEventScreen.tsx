import React, { useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { CameraView, useCameraPermissions } from 'expo-camera';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import { BadgeEarnedSheet } from '../components/BadgeEarnedSheet';
import { useEventCheckIn, EventCheckInResult } from '../hooks/useEventCheckIn';
import { parseEventQr } from '../constants/events';
import { colors } from '../constants/theme';
import { RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'ScanEvent'>;

// Point the camera at an event's QR code to check in and earn its badge
export function ScanEventScreen({ navigation }: Props) {
  const [permission, requestPermission] = useCameraPermissions();
  const { checkIn, isWorking } = useEventCheckIn();
  const [error, setError] = useState('');
  const [result, setResult] = useState<EventCheckInResult | null>(null);
  const handling = useRef(false); // the camera reports the same code many times a second

  async function handleScan(scanned: string) {
    if (handling.current) return;
    handling.current = true;
    setError('');
    const eventId = parseEventQr(scanned);
    if (!eventId) {
      setError('That QR code is not a Wheeln event.');
      return;
    }
    const answer = await checkIn(eventId);
    if (answer.error) setError(answer.error);
    else if (answer.result) setResult(answer.result);
  }

  function scanAgain() {
    setError('');
    handling.current = false;
  }

  if (!permission) return <View style={styles.screen} />;

  if (!permission.granted) {
    return (
      <View style={[styles.screen, styles.center]}>
        <Text style={styles.title}>Camera needed</Text>
        <Text style={styles.body}>
          Wheeln uses the camera only to read an event's QR code.
        </Text>
        {permission.canAskAgain ? (
          <TouchableOpacity style={styles.button} onPress={requestPermission}>
            <Text style={styles.buttonText}>Allow camera</Text>
          </TouchableOpacity>
        ) : (
          <Text style={styles.body}>
            Camera access is turned off. Turn it on for Wheeln in your phone's settings.
          </Text>
        )}
      </View>
    );
  }

  return (
    <View style={styles.screen}>
      {result === null && (
        <CameraView
          style={StyleSheet.absoluteFill}
          facing="back"
          barcodeScannerSettings={{ barcodeTypes: ['qr'] }}
          onBarcodeScanned={(e) => handleScan(e.data)}
        />
      )}

      {result === null && (
        <View style={styles.overlay} pointerEvents="box-none">
          <View style={styles.frame} />
          <Text style={styles.hint}>Point the camera at the event's QR code</Text>
          {isWorking && <ActivityIndicator color={colors.accent} style={styles.spinner} />}
        </View>
      )}

      {error !== '' && (
        <View style={styles.errorBox}>
          <Text style={styles.errorText}>{error}</Text>
          <TouchableOpacity style={styles.button} onPress={scanAgain}>
            <Text style={styles.buttonText}>Scan again</Text>
          </TouchableOpacity>
        </View>
      )}

      {result !== null && result.badge === null && (
        <View style={[styles.screen, styles.center]}>
          <Text style={styles.title}>You're checked in!</Text>
          <Text style={styles.body}>{result.eventName}</Text>
          <Text style={styles.note}>Your check-in is on the Feed.</Text>
          <TouchableOpacity style={styles.button} onPress={() => navigation.goBack()}>
            <Text style={styles.buttonText}>Done</Text>
          </TouchableOpacity>
        </View>
      )}

      <BadgeEarnedSheet
        badges={result?.badge ? [result.badge] : []}
        onContinue={() => navigation.goBack()}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  center: { alignItems: 'center', justifyContent: 'center', padding: 24 },
  overlay: { position: 'absolute', top: 0, left: 0, right: 0, bottom: 0, alignItems: 'center', justifyContent: 'center' },
  frame: {
    width: 240,
    height: 240,
    borderWidth: 3,
    borderColor: colors.accent,
    borderRadius: 16,
  },
  hint: {
    color: colors.text,
    fontSize: 15,
    fontWeight: '700',
    marginTop: 18,
    backgroundColor: 'rgba(0,0,0,0.6)',
    paddingHorizontal: 12,
    paddingVertical: 6,
    borderRadius: 8,
    overflow: 'hidden',
  },
  spinner: { marginTop: 16 },
  errorBox: {
    position: 'absolute',
    left: 16,
    right: 16,
    bottom: 40,
    backgroundColor: colors.card,
    borderRadius: 12,
    padding: 16,
    alignItems: 'center',
  },
  errorText: { color: colors.error, fontSize: 15, textAlign: 'center', marginBottom: 12 },
  note: { color: colors.textMuted, fontSize: 14, textAlign: 'center', marginBottom: 12 },
  title: { color: colors.accent, fontSize: 24, fontWeight: '900', textAlign: 'center' },
  body: { color: colors.text, fontSize: 16, textAlign: 'center', marginVertical: 12 },
  button: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingHorizontal: 24,
    paddingVertical: 12,
    marginTop: 8,
  },
  buttonText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
