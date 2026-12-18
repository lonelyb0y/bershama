export const STRENGTH_UNITS = ['mg', 'g', 'mcg', 'ml', 'IU', '%', 'units'] as const;
export const STOCK_UNITS = ['BOX', 'STRIP', 'BOTTLE', 'TUBE', 'VIAL', 'SACHET', 'KIT'] as const;
export const PRODUCT_FORMS = [
  'TABLET', 'CAPSULE', 'SYRUP', 'SUSPENSION', 'INJECTION', 'VIAL',
  'SACHET', 'CREAM', 'OINTMENT', 'SUPPOSITORY', 'DROPS', 'INHALER', 'PATCH',
  'UNSPECIFIED',
] as const;
export const DOSAGE_FORM_NAME_MAX_LENGTH = 200;

export function isUuid(value: unknown): value is string {
  return typeof value === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
}
