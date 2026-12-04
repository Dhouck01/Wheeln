import { create } from 'zustand';
import { FeedMode, Post } from '../types';

interface FeedState {
  posts: Post[];
  mode: FeedMode;
  // Check-ins on the open place page. Kept here so a like or comment shows on
  // both that page and the Feed.
  placePosts: Post[];
  setPlacePosts: (posts: Post[]) => void;
  appendPlacePosts: (posts: Post[]) => void;
  // Your own check-ins on the Profile tab, kept here for the same reason
  myPosts: Post[];
  setMyPosts: (posts: Post[]) => void;
  appendMyPosts: (posts: Post[]) => void;
  // Check-ins on the open profile of another person, kept here for the same reason
  personPosts: Post[];
  setPersonPosts: (posts: Post[]) => void;
  appendPersonPosts: (posts: Post[]) => void;
  setPosts: (posts: Post[]) => void;
  appendPosts: (posts: Post[]) => void;
  updatePost: (postId: string, changes: Partial<Post>) => void;
  // Takes a deleted post out of every list
  removePost: (postId: string) => void;
  // Takes a blocked person's posts out of every list
  removeUserPosts: (userId: string) => void;
  setMode: (mode: FeedMode) => void;
  clearFeed: () => void;
  // Goes up by one when something (like a new check-in) means the feed should reload
  reloadCount: number;
  requestReload: () => void;
}

// Adds a page of posts, skipping anything already in the list
function addNew(list: Post[], more: Post[]): Post[] {
  const seen = new Set(list.map((p) => p.id));
  return [...list, ...more.filter((p) => !seen.has(p.id))];
}

// A loaded post, wherever it is. The place page's copy is the newer one.
export function findPost(postId: string): Post | undefined {
  const { posts, placePosts, myPosts, personPosts } = useFeedStore.getState();
  const match = (p: Post) => p.id === postId;
  return placePosts.find(match) ?? personPosts.find(match) ?? myPosts.find(match) ?? posts.find(match);
}

export const useFeedStore = create<FeedState>()((set) => ({
  posts: [],
  mode: 'community',
  placePosts: [],
  setPlacePosts: (placePosts) => set({ placePosts }),
  appendPlacePosts: (more) => set((state) => ({ placePosts: addNew(state.placePosts, more) })),
  myPosts: [],
  setMyPosts: (myPosts) => set({ myPosts }),
  appendMyPosts: (more) => set((state) => ({ myPosts: addNew(state.myPosts, more) })),
  personPosts: [],
  setPersonPosts: (personPosts) => set({ personPosts }),
  appendPersonPosts: (more) => set((state) => ({ personPosts: addNew(state.personPosts, more) })),
  setPosts: (posts) => set({ posts }),
  appendPosts: (more) => set((state) => ({ posts: addNew(state.posts, more) })),
  updatePost: (postId, changes) =>
    set((state) => {
      const apply = (p: Post) => (p.id === postId ? { ...p, ...changes } : p);
      return {
        posts: state.posts.map(apply),
        placePosts: state.placePosts.map(apply),
        myPosts: state.myPosts.map(apply),
        personPosts: state.personPosts.map(apply),
      };
    }),
  removePost: (postId) =>
    set((state) => {
      const keep = (p: Post) => p.id !== postId;
      return {
        posts: state.posts.filter(keep),
        placePosts: state.placePosts.filter(keep),
        myPosts: state.myPosts.filter(keep),
        personPosts: state.personPosts.filter(keep),
      };
    }),
  removeUserPosts: (userId) =>
    set((state) => {
      const keep = (p: Post) => p.user_id !== userId;
      return {
        posts: state.posts.filter(keep),
        placePosts: state.placePosts.filter(keep),
        myPosts: state.myPosts.filter(keep),
        personPosts: state.personPosts.filter(keep),
      };
    }),
  setMode: (mode) => set({ mode }),
  clearFeed: () => set({ posts: [] }),
  reloadCount: 0,
  requestReload: () => set((state) => ({ reloadCount: state.reloadCount + 1 })),
}));
