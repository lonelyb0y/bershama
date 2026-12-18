// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';

const { state } = vi.hoisted(() => ({ state: { value: 'watching' } }));
vi.mock('@/lib/delivery/use-live-position', () => ({
  useLivePosition: () => ({ state: state.value, lastSentAt: null }),
}));
vi.mock('next-intl', () => ({
  useTranslations: () => (key: string) => key,
}));

import { LivePositionReporter } from './live-position-reporter';

afterEach(cleanup);

it('announces a denied location permission', () => {
  state.value = 'denied';
  render(<LivePositionReporter tripId="trip" enabled />);
  expect(screen.getByRole('status')).toHaveTextContent('positionDenied');
});

it('stays quiet while sharing normally', () => {
  state.value = 'watching';
  render(<LivePositionReporter tripId="trip" enabled />);
  expect(screen.getByRole('status')).toHaveTextContent('');
});
