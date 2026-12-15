'use client';

import type { ComponentProps } from 'react';
import { useRouter } from 'next/navigation';

import { RequisitionLineEditor } from './requisition-line-editor';

/**
 * Server pages cannot pass a `router.refresh()` handler to the client editor,
 * so this wrapper supplies the required `onChanged` itself.
 */
export function RequisitionLineEditorWithRefresh(
  props: Omit<ComponentProps<typeof RequisitionLineEditor>, 'onChanged'>,
) {
  const router = useRouter();
  return <RequisitionLineEditor {...props} onChanged={() => router.refresh()} />;
}
