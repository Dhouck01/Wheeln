import { create } from 'zustand';

// The ids of the places the signed-in person saved ("I want to go!").
// Shared so a button on the Feed, a place page and the saved list always agree.
interface SavedState {
  ownerId: string | null; // whose list this is; reloaded if a different person signs in
  ids: string[];
  setList: (ownerId: string, ids: string[]) => void;
  add: (id: string) => void;
  remove: (id: string) => void;
}

export const useSavedStore = create<SavedState>((set) => ({
  ownerId: null,
  ids: [],
  setList: (ownerId, ids) => set({ ownerId, ids }),
  add: (id) => set((s) => (s.ids.includes(id) ? s : { ids: [id, ...s.ids] })),
  remove: (id) => set((s) => ({ ids: s.ids.filter((x) => x !== id) })),
}));
