import { ReportReason } from '../types';

export const REPORT_REASONS: { value: ReportReason; label: string }[] = [
  { value: 'offensive', label: 'Offensive or abusive' },
  { value: 'spam', label: 'Spam or advertising' },
  { value: 'unsafe', label: 'Dangerous or illegal' },
  { value: 'other', label: 'Something else' },
];

export const MAX_REPORT_NOTE_LENGTH = 300; // matches the database limit
