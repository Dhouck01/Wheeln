import React, { useEffect, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  FlatList,
  KeyboardAvoidingView,
  Modal,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import Ionicons from '@expo/vector-icons/Ionicons';
import { formatDistanceToNowStrict } from 'date-fns';
import { ReportForm } from './ReportForm';
import { confirmBlock } from './confirmBlock';
import { useBlockPerson } from '../hooks/useBlocks';
import { useComments } from '../hooks/useFeed';
import { useOpenProfile } from '../hooks/useOpenProfile';
import { findPost } from '../store/feedStore';
import { colors, MAX_COMMENT_LENGTH } from '../constants/theme';

interface Props {
  postId: string | null; // null = sheet closed
  profileId: string | undefined;
  onClose: () => void;
}

// A panel that slides up showing a post's comments and a box to add one
export function CommentSheet({ postId, profileId, onClose }: Props) {
  const { comments, isLoading, isSending, error, addComment, removeComment, removeCommentsBy } =
    useComments(postId, profileId);
  const blockPerson = useBlockPerson(profileId);
  const { openPerson, openMine } = useOpenProfile();
  const [text, setText] = useState('');
  // The comment being reported. The form shows in place of the list, because a
  // second pop-up on top of this one does not work well on iPhone.
  const [reportId, setReportId] = useState<string | null>(null);

  // Start with an empty text box each time a different post is opened
  useEffect(() => {
    setText('');
    setReportId(null);
  }, [postId]);

  async function block(userId: string) {
    // If the check-in is theirs it disappears too, so close the comments
    const isTheirPost = !!postId && findPost(postId)?.user_id === userId;
    if (!(await blockPerson(userId))) return;
    if (isTheirPost) onClose();
    else removeCommentsBy(userId);
  }

  // Closes the sheet first, then opens the page once the sheet has slid away
  // (opening a screen while a pop-up is still closing can fail on iPhone)
  function openAuthor(userId: string) {
    onClose();
    setTimeout(() => (userId === profileId ? openMine() : openPerson(userId)), 350);
  }

  function openMenu(commentId: string, userId: string, name: string) {
    Alert.alert('Comment by @' + name, undefined, [
      { text: 'Report', style: 'destructive', onPress: () => setReportId(commentId) },
      {
        text: 'Block',
        style: 'destructive',
        onPress: () => confirmBlock(name, () => block(userId)),
      },
      { text: 'Cancel', style: 'cancel' },
    ]);
  }

  async function handleSend() {
    const saved = await addComment(text);
    if (saved) setText('');
  }

  return (
    <Modal visible={postId !== null} transparent animationType="slide" onRequestClose={onClose}>
      <KeyboardAvoidingView
        style={styles.overlay}
        behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      >
        <Pressable style={styles.backdrop} onPress={onClose} />
        <View style={styles.sheet}>
          {reportId !== null ? (
            <ReportForm
              target={{ type: 'comment', id: reportId }}
              profileId={profileId}
              onCancel={() => setReportId(null)}
              onSent={() => {
                removeComment(reportId);
                setReportId(null);
              }}
            />
          ) : (
            <>
              <View style={styles.titleRow}>
                <Text style={styles.title}>Comments</Text>
                <TouchableOpacity onPress={onClose} accessibilityLabel="Close comments">
                  <Text style={styles.close}>✕</Text>
                </TouchableOpacity>
              </View>

              {isLoading ? (
                <ActivityIndicator color={colors.accent} style={styles.loading} />
              ) : (
                <FlatList
                  data={comments}
                  keyExtractor={(c) => c.id}
                  style={styles.list}
                  ListEmptyComponent={<Text style={styles.empty}>No comments yet. Be the first.</Text>}
                  renderItem={({ item }) => (
                    <View style={styles.comment}>
                      <View style={styles.commentBody}>
                        <Text style={styles.commentName}>
                          <Text onPress={() => openAuthor(item.user_id)}>
                            @{item.users?.username ?? 'unknown'}
                          </Text>{' '}
                          <Text style={styles.commentTime}>
                            {formatDistanceToNowStrict(new Date(item.created_at), { addSuffix: true })}
                          </Text>
                        </Text>
                        <Text style={styles.commentText}>{item.message}</Text>
                      </View>
                      {!!profileId && item.user_id !== profileId && (
                        <TouchableOpacity
                          style={styles.more}
                          onPress={() => openMenu(item.id, item.user_id, item.users?.username ?? 'unknown')}
                          accessibilityLabel="Comment options"
                        >
                          <Ionicons name="ellipsis-horizontal" size={18} color={colors.textMuted} />
                        </TouchableOpacity>
                      )}
                    </View>
                  )}
                />
              )}

              {error !== '' && <Text style={styles.error}>{error}</Text>}

              <View style={styles.inputRow}>
                <TextInput
                  style={styles.input}
                  value={text}
                  onChangeText={setText}
                  placeholder="Add a comment…"
                  placeholderTextColor={colors.inactive}
                  maxLength={MAX_COMMENT_LENGTH}
                  multiline
                />
                <TouchableOpacity
                  style={[styles.send, (text.trim() === '' || isSending) && styles.sendDisabled]}
                  onPress={handleSend}
                  disabled={text.trim() === '' || isSending}
                >
                  {isSending ? (
                    <ActivityIndicator color={colors.text} />
                  ) : (
                    <Text style={styles.sendText}>Post</Text>
                  )}
                </TouchableOpacity>
              </View>
            </>
          )}
        </View>
      </KeyboardAvoidingView>
    </Modal>
  );
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end' },
  backdrop: { ...StyleSheet.absoluteFill, backgroundColor: 'rgba(0,0,0,0.6)' },
  sheet: {
    backgroundColor: colors.card,
    borderTopLeftRadius: 16,
    borderTopRightRadius: 16,
    maxHeight: '75%',
    minHeight: '45%',
    paddingBottom: 24,
  },
  titleRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    padding: 16,
    borderBottomColor: colors.border,
    borderBottomWidth: 1,
  },
  title: { color: colors.text, fontSize: 17, fontWeight: '800' },
  close: { color: colors.textMuted, fontSize: 20 },
  loading: { marginVertical: 32 },
  list: { paddingHorizontal: 16 },
  empty: { color: colors.textMuted, textAlign: 'center', marginVertical: 32 },
  comment: { flexDirection: 'row', alignItems: 'flex-start', paddingVertical: 10 },
  commentBody: { flex: 1 },
  more: { paddingLeft: 12, paddingVertical: 4 },
  commentName: { color: colors.text, fontSize: 14, fontWeight: '700' },
  commentTime: { color: colors.inactive, fontSize: 12, fontWeight: '400' },
  commentText: { color: colors.text, fontSize: 15, marginTop: 2, lineHeight: 20 },
  error: { color: colors.error, fontSize: 13, paddingHorizontal: 16, paddingTop: 8 },
  inputRow: { flexDirection: 'row', alignItems: 'flex-end', paddingHorizontal: 16, paddingTop: 10 },
  input: {
    flex: 1,
    backgroundColor: colors.background,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    color: colors.text,
    fontSize: 15,
    paddingHorizontal: 12,
    paddingVertical: 10,
    maxHeight: 100,
  },
  send: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingHorizontal: 16,
    paddingVertical: 11,
    marginLeft: 8,
    minWidth: 60,
    alignItems: 'center',
  },
  sendDisabled: { opacity: 0.4 },
  sendText: { color: colors.text, fontWeight: '700', fontSize: 15 },
});
