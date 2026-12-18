// @vitest-environment jsdom
//
// The lazy chart boundary: a skeleton until the panel is near the viewport.

import { act, cleanup, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { DeferredBarTrendChart } from './deferred-bar-trend';

const POINTS = [{ label: 'Jan', value: 10, display: '10' }];

class FakeIntersectionObserver {
  static callback: IntersectionObserverCallback | null = null;
  root = null;
  rootMargin = '';
  thresholds = [];
  constructor(callback: IntersectionObserverCallback) {
    FakeIntersectionObserver.callback = callback;
  }
  observe() {}
  unobserve() {}
  disconnect() {}
  takeRecords() {
    return [];
  }
}

describe('DeferredBarTrendChart', () => {
  beforeEach(() => {
    FakeIntersectionObserver.callback = null;
    vi.stubGlobal('IntersectionObserver', FakeIntersectionObserver);
  });

  afterEach(() => {
    cleanup();
    vi.unstubAllGlobals();
  });

  it('shows a sized skeleton until the panel is near the viewport', async () => {
    render(<DeferredBarTrendChart points={POINTS} ariaLabel="Delivered margin" />);

    expect(screen.getByTestId('bar-trend-skeleton')).toBeInTheDocument();
    expect(screen.queryByTestId('bar-trend-chart')).toBeNull();

    await act(async () => {
      FakeIntersectionObserver.callback?.(
        [{ isIntersecting: true } as IntersectionObserverEntry],
        {} as IntersectionObserver,
      );
    });

    expect(await screen.findByTestId('bar-trend-chart', {}, { timeout: 5000 })).toBeInTheDocument();
  });

  it('stays deferred until the observer reports an intersection', async () => {
    render(<DeferredBarTrendChart points={POINTS} ariaLabel="Delivered margin" />);

    await act(async () => {
      FakeIntersectionObserver.callback?.(
        [{ isIntersecting: false } as IntersectionObserverEntry],
        {} as IntersectionObserver,
      );
    });

    expect(screen.getByTestId('bar-trend-skeleton')).toBeInTheDocument();
    expect(screen.queryByTestId('bar-trend-chart')).toBeNull();
  });

  it('renders the chart immediately when IntersectionObserver is unavailable', async () => {
    vi.stubGlobal('IntersectionObserver', undefined);
    render(<DeferredBarTrendChart points={POINTS} ariaLabel="Delivered margin" />);

    expect(await screen.findByTestId('bar-trend-chart', {}, { timeout: 5000 })).toBeInTheDocument();
  });
});
