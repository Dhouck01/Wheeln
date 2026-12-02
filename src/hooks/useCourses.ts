import { useCallback, useEffect, useRef, useState } from 'react';
import supabase from '../lib/supabase';
import { Course } from '../types';

const COURSE_COLUMNS =
  'id, location_id, name, status, avg_rating, avg_difficulty, total_checkins';

// Same tidy-up the database does: trim the ends and squash repeated spaces
export function tidyTrailName(name: string): string {
  return name.trim().replace(/\s+/g, ' ');
}

// Words too common to suggest that two trails are the same one
const COMMON_WORDS = ['the', 'trail', 'loop', 'road', 'track', 'course'];

function significantWords(name: string): string[] {
  return tidyTrailName(name)
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter((w) => w.length >= 3 && !COMMON_WORDS.includes(w));
}

// Trails already listed whose names look like what is being typed
export function findSimilarTrails(typed: string, courses: Course[]): Course[] {
  const text = tidyTrailName(typed).toLowerCase();
  if (text.length < 3) return [];
  const words = significantWords(text);
  return courses.filter((course) => {
    const name = course.name.toLowerCase();
    if (name.includes(text) || text.includes(name)) return true;
    return significantWords(name).some((w) => words.includes(w));
  });
}

// The trails at one place. The database only returns approved trails plus your
// own pending ones.
export function useCourses(locationId: string) {
  const [courses, setCourses] = useState<Course[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState('');
  const [isAdding, setIsAdding] = useState(false);
  const [addError, setAddError] = useState('');
  const requestId = useRef(0);

  const load = useCallback(async () => {
    const myRequest = ++requestId.current;
    setIsLoading(true);
    setError('');
    const { data, error: dbError } = await supabase
      .from('courses')
      .select(COURSE_COLUMNS)
      .eq('location_id', locationId)
      .neq('status', 'removed')
      .order('name', { ascending: true });
    if (myRequest !== requestId.current) return;
    if (dbError) setError(dbError.message);
    else setCourses((data ?? []) as Course[]);
    setIsLoading(false);
  }, [locationId]);

  useEffect(() => {
    load();
  }, [load]);

  // Adds a new trail (it starts as pending). Returns it, or null if it was refused.
  async function addCourse(rawName: string): Promise<Course | null> {
    if (isAdding) return null;
    setIsAdding(true);
    setAddError('');
    try {
      const { data, error: dbError } = await supabase
        .from('courses')
        .insert({ location_id: locationId, name: tidyTrailName(rawName) })
        .select(COURSE_COLUMNS)
        .single();
      if (dbError) {
        // 23505 = the name is already taken at this place
        setAddError(
          dbError.code === '23505'
            ? 'That name is already used here. It may be waiting for approval.'
            : dbError.message
        );
        return null;
      }
      const added = data as Course;
      setCourses((prev) => [...prev, added].sort((a, b) => a.name.localeCompare(b.name)));
      return added;
    } catch (e: any) {
      setAddError(e?.message ?? 'Could not add the trail. Try again.');
      return null;
    } finally {
      setIsAdding(false);
    }
  }

  return { courses, isLoading, error, reload: load, addCourse, isAdding, addError, setAddError };
}
