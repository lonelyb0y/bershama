'use client';

import { useActionState, useState, useTransition } from 'react';

import { addDosageForm, saveProduct, type ActionResult } from '@/app/[locale]/admin/inventory/products/actions';
import type { Product } from '@/lib/types';
import { RegisterLookup } from '@/components/inventory/register-lookup';
import {
  DOSAGE_FORM_NAME_MAX_LENGTH, PRODUCT_FORMS, STOCK_UNITS, STRENGTH_UNITS,
} from '@/lib/product-validation';

export interface ProductFormLabels {
  titleNew: string;
  /** The drug-register lookup block. Grouped so it reads as one thing in the list. */
  register: {
    title: string;
    placeholder: string;
    searching: string;
    noResults: string;
    use: string;
    provenance: string;
  };
  titleEdit: string;
  sku: string;
  nameEn: string;
  nameAr: string;
  genericNameEn: string;
  genericNameAr: string;
  brand: string;
  form: string;
  /** The "+" control beside the dosage-form picker. */
  addForm: string;
  newFormNameEn: string;
  newFormNameAr: string;
  strength: string;
  strengthUnit: string;
  packSize: string;
  uom: string;
  atcCode: string;
  gtin: string;
  edaRegNo: string;
  requiresPrescription: string;
  isControlled: string;
  isColdChain: string;
  shelfLifeMonths: string;
  sellPrice: string;
  sellPriceHint: string;
  isActive: string;
  facility: string;
  code: string;
  kind: string;
  tempMinC: string;
  tempMaxC: string;
  submit: string;
  cancel: string;
  saved: string;
  created: string;
  titleNewLocation: string;
  locationSaved: string;
  submitLocation: string;
}

/**
 * The product form, and the location form, as one collapsible panel.
 *
 * A client component because it needs the action's per-field errors on the
 * client; everything it renders is a plain form, and the submit is a server
 * action rather than fetch, so there is no client-side copy of the save logic to
 * drift out of step with the server's.
 *
 * Field errors are shown next to the field they belong to. A single banner
 * saying "validation failed" for a twenty-field form makes the user hunt, and
 * hunting through a catalogue form is how you get the wrong SKU saved.
 */
export interface DosageFormOption {
  id: string;
  nameEn: string;
  nameAr: string;
  isActive: boolean;
}

export function ProductForm({
  canWrite,
  editing,
  dosageForms,
  labels: l,
}: {
  canWrite: boolean;
  editing: Product | null;
  dosageForms: DosageFormOption[];
  labels: ProductFormLabels;
}) {
  const [state, formAction, pending] = useActionState<ActionResult, FormData>(saveProduct, {
    ok: false,
    errors: [],
  });

  // The picker is controlled so a form added at runtime can be selected in place.
  const [forms, setForms] = useState(dosageForms);
  const [formChoice, setFormChoice] = useState(
    editing?.dosageFormId ? `custom:${editing.dosageFormId}` : editing?.form ?? 'TABLET',
  );
  const [addingForm, setAddingForm] = useState(false);
  const [newFormEn, setNewFormEn] = useState('');
  const [newFormAr, setNewFormAr] = useState('');
  const [addFormError, setAddFormError] = useState<string | null>(null);
  const [addPending, startAdd] = useTransition();

  function addForm() {
    startAdd(async () => {
      const result = await addDosageForm({ nameEn: newFormEn, nameAr: newFormAr });
      if (!result.ok || !result.form) {
        setAddFormError(result.message ?? 'could not add the form');
        return;
      }
      const added = result.form;
      setForms((current) => [...current, { ...added, isActive: true }]);
      setFormChoice(`custom:${added.id}`);
      setAddingForm(false);
      setNewFormEn('');
      setNewFormAr('');
      setAddFormError(null);
    });
  }

  if (!canWrite) return null;

  const errorFor = (field: string) => state.errors.find((e) => e.field === field)?.message;

  return (
    <details
      open={editing !== null || state.ok || state.errors.length > 0}
      className="w-fit max-w-full rounded-xl border"
    >
      <summary className="cursor-pointer rounded-lg px-3 py-2 text-sm font-medium select-none hover:bg-[color:var(--text-muted)]/10">
        {editing ? l.titleEdit : l.titleNew}
      </summary>

      <form action={formAction} className="w-[min(40rem,92vw)] space-y-4 border-t p-4">
        {editing && <input type="hidden" name="id" value={editing.id} />}

        {state.ok && (
          <p className="rounded-lg border border-emerald-500/40 bg-emerald-500/5 px-3 py-2 text-sm text-emerald-600">
            {state.message === 'created' ? l.created : l.saved}
          </p>
        )}
        {errorFor('id') && <p role="alert" className="text-sm text-red-500">{errorFor('id')}</p>}

        {/* Above the fields, because the point is to avoid filling them. Someone who does
            not want to type fourteen fields by hand should not have to scroll past all
            fourteen to find the way out. */}
        <RegisterLookup labels={l.register} />

        <div className="grid gap-4 sm:grid-cols-2">
          <Field label={l.sku} name="sku" defaultValue={editing?.sku} error={errorFor('sku')} required dir="ltr" />
          <Field label={l.nameEn} name="nameEn" defaultValue={editing?.nameEn} error={errorFor('nameEn')} required />
          <Field label={l.nameAr} name="nameAr" defaultValue={editing?.nameAr} error={errorFor('nameAr')} required dir="rtl" />
          <Field label={l.genericNameEn} name="genericNameEn" defaultValue={editing?.genericNameEn ?? ''} error={errorFor('genericNameEn')} />
          <Field label={l.genericNameAr} name="genericNameAr" defaultValue={editing?.genericNameAr ?? ''} error={errorFor('genericNameAr')} dir="rtl" />
          <Field label={l.brand} name="brand" defaultValue={editing?.brand ?? ''} error={errorFor('brand')} />
          {/* A select, not a text input: the database holds an enum, so free text
              could only ever be right by luck. Tenant-defined forms are listed
              after it and submitted as custom:<id>. */}
          <div className="block">
            <label htmlFor="product-form-choice" className="mb-1 block text-xs font-medium">{l.form}</label>
            <div className="flex gap-2">
              <select
                id="product-form-choice"
                name="form"
                aria-invalid={Boolean(errorFor('form'))}
                aria-describedby={errorFor('form') ? 'product-form-choice-error' : undefined}
                value={formChoice}
                onChange={(event) => setFormChoice(event.target.value)}
                className="w-full rounded-lg border px-3 py-2 text-sm"
              >
                {PRODUCT_FORMS.map((dosageForm) => (
                  <option key={dosageForm} value={dosageForm}>
                    {dosageForm}
                  </option>
                ))}
                {forms.map((dosageForm) => (
                  <option
                    key={dosageForm.id}
                    value={`custom:${dosageForm.id}`}
                    disabled={!dosageForm.isActive && dosageForm.id !== editing?.dosageFormId}
                  >
                    {dosageForm.nameEn} · {dosageForm.nameAr}
                  </option>
                ))}
              </select>
              <button
                type="button"
                onClick={() => setAddingForm((open) => !open)}
                aria-expanded={addingForm}
                aria-label={l.addForm}
                title={l.addForm}
                className="shrink-0 rounded-lg border px-3 text-lg leading-none hover:bg-[color:var(--text-muted)]/10"
              >
                +
              </button>
            </div>
            {errorFor('form') && (
              <p id="product-form-choice-error" role="alert" className="mt-1 text-xs text-red-500">
                {errorFor('form')}
              </p>
            )}
            {addingForm && (
              <div className="mt-2 flex flex-wrap items-end gap-2">
                <label className="text-xs">
                  <span className="mb-1 block font-medium">{l.newFormNameEn}</span>
                  <input
                    maxLength={DOSAGE_FORM_NAME_MAX_LENGTH}
                    value={newFormEn}
                    onChange={(event) => setNewFormEn(event.target.value)}
                    dir="ltr"
                    className="rounded-lg border px-2 py-1 text-sm"
                  />
                </label>
                <label className="text-xs">
                  <span className="mb-1 block font-medium">{l.newFormNameAr}</span>
                  <input
                    maxLength={DOSAGE_FORM_NAME_MAX_LENGTH}
                    value={newFormAr}
                    onChange={(event) => setNewFormAr(event.target.value)}
                    dir="rtl"
                    className="rounded-lg border px-2 py-1 text-sm"
                  />
                </label>
                <button
                  type="button"
                  onClick={addForm}
                  disabled={addPending || !newFormEn.trim() || !newFormAr.trim()}
                  className="rounded-lg border px-3 py-1 text-sm disabled:opacity-50"
                >
                  {l.addForm}
                </button>
              </div>
            )}
            {addFormError && <p className="mt-1 text-xs text-red-600">{addFormError}</p>}
          </div>
          <Field label={l.strength} name="strength" defaultValue={editing?.strength} error={errorFor('strength')} required dir="ltr" />
          {/* A select, not a text input: the database holds an enum, so a free-text field can
              only ever be right by luck. The placeholder value keeps the field
              optional -- a product with no strength unit is legal -- while the options
              are exactly the enum's members. */}
              <label className="block">
                <span className="mb-1 block text-xs font-medium">{l.strengthUnit}</span>
                <select
                  name="strengthUnit"
                  aria-invalid={Boolean(errorFor('strengthUnit'))}
                  aria-describedby={errorFor('strengthUnit') ? 'strengthUnit-error' : undefined}
                  defaultValue={editing?.strengthUnit ?? ''}
                  className="w-full rounded-lg border px-3 py-2 text-sm"
                >
                  <option value="">—</option>
                  {STRENGTH_UNITS.map((unit) => (
                    <option key={unit} value={unit}>
                      {unit}
                    </option>
                  ))}
                </select>
                {errorFor('strengthUnit') && (
                  <p id="strengthUnit-error" role="alert" className="mt-1 text-xs text-red-500">{errorFor('strengthUnit')}</p>
                )}
              </label>
          <Field label={l.packSize} name="packSize" type="number" defaultValue={editing?.packSize ?? 1} error={errorFor('packSize')} required dir="ltr" />
          {/* Also an enum, and also was a text input. Its default was the string "unit",
                which is not a member of private.stock_unit -- so every create sent an
                invalid value and the database refused it. Same shape of mistake as the
                strength unit beside it, and the same fix. */}
              <label className="block">
                <span className="mb-1 block text-xs font-medium">{l.uom}</span>
                <select
                  name="uom"
                  aria-invalid={Boolean(errorFor('uom'))}
                  aria-describedby={errorFor('uom') ? 'uom-error' : undefined}
                  defaultValue={editing?.uom ?? 'BOX'}
                  className="w-full rounded-lg border px-3 py-2 text-sm"
                >
                  {STOCK_UNITS.map((unit) => (
                    <option key={unit} value={unit}>
                      {unit}
                    </option>
                  ))}
                </select>
                {errorFor('uom') && (
                  <p id="uom-error" role="alert" className="mt-1 text-xs text-red-500">{errorFor('uom')}</p>
                )}
              </label>
          <Field label={l.atcCode} name="atcCode" defaultValue={editing?.atcCode ?? ''} error={errorFor('atcCode')} dir="ltr" placeholder="N02BE01" />
          <Field label={l.gtin} name="gtin" defaultValue={editing?.gtin ?? ''} error={errorFor('gtin')} dir="ltr" inputMode="numeric" />
          <Field label={l.edaRegNo} name="edaRegNo" defaultValue={editing?.edaRegNo ?? ''} error={errorFor('edaRegNo')} dir="ltr" />
          <Field label={l.shelfLifeMonths} name="shelfLifeMonths" type="number" defaultValue={editing?.shelfLifeMonths ?? 24} error={errorFor('shelfLifeMonths')} required dir="ltr" />
          {/* Price, in pounds, converted to piastres by the action. text rather than
              number because a number input drops the trailing zero a price needs --
              "125" entered as 125.00 becomes 125 and a margin is off by a factor of
              a hundred. inputMode keeps the numeric keypad on a phone. */}
          <Field
            label={l.sellPrice}
            name="sellPrice"
            defaultValue={editing && editing.sellPriceMinor > 0 ? (editing.sellPriceMinor / 100).toFixed(2) : ''}
            error={errorFor('sellPrice')}
            placeholder="0.00"
            inputMode="decimal"
            dir="ltr"
          />
          <p className="-mt-2 text-xs text-[color:var(--text-muted)]">{l.sellPriceHint}</p>
        </div>

        <fieldset className="flex flex-wrap gap-4">
          <Check label={l.requiresPrescription} name="requiresPrescription" defaultChecked={editing?.requiresPrescription ?? false} />
          <Check label={l.isControlled} name="isControlled" defaultChecked={editing?.isControlled ?? false} />
          <Check label={l.isColdChain} name="isColdChain" defaultChecked={editing?.isColdChain ?? false} />
          {/* Checked when new; an unchecked box is omitted and parsed as false on update. */}
          <Check label={l.isActive} name="isActive" defaultChecked={editing?.isActive ?? true} />
        </fieldset>

        <div className="flex items-center gap-2">
          <button
            type="submit"
            disabled={pending}
            className="rounded-lg bg-[var(--color-brand-600)] px-4 py-2 text-sm font-medium text-white hover:bg-[var(--color-brand-700)] disabled:opacity-60"
          >
            {l.submit}
          </button>
          {editing && (
            <span className="text-[color:var(--text-muted)] text-xs">
              {l.cancel}
            </span>
          )}
        </div>
      </form>
    </details>
  );
}

function Field({
  label,
  name,
  error,
  required,
  type = 'text',
  dir,
  placeholder,
  ...rest
}: {
  label: string;
  name: string;
  error?: string;
  required?: boolean;
  type?: string;
  dir?: 'ltr' | 'rtl';
  defaultValue?: string | number;
  placeholder?: string;
  inputMode?: 'numeric' | 'decimal' | 'text';
}) {
  return (
    <div>
      {/*
        The label lives inside the field and rises out of it, the same as every
        other form in the product. A stack of a caption and an empty box asks
        the person filling it in to work out what goes where; a field that
        says what it wants reads like a sentence.

        The label is a real <label for>, so the accessible name is unchanged.
        The `id` on the input is the field's name, which is unique in this form.
      */}
      <div className="pf-field" data-own-hint={placeholder ? 'true' : undefined}>
        <input
          id={name}
          name={name}
          type={type}
          dir={dir}
          // Forwarded, not just used to draw the asterisk above. The prop was consumed
          // by this component and never reached the input, so a field the form called
          // required was not required: the browser submitted it empty and the database
          // refused the row with a constraint name -- no client-side message, and an
          // error about a table the person filling in a form has never heard of.
          required={required}
          // A single space when there is nothing to suggest, so that
          // `:placeholder-shown` can tell an empty field from a filled one.
          placeholder={placeholder ?? ' '}
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? `${name}-error` : undefined}
          className={`w-full rounded-2xl border border-[var(--border-control)] px-3 text-sm ${error ? 'border-red-500' : ''}`}
          {...rest}
        />
        <label htmlFor={name} className="pf-field__label">
          {label}
          {required && (
            <span aria-hidden="true" className="ms-1 text-[var(--color-stock-critical)]">
              *
            </span>
          )}
        </label>
      </div>
      {error && (
        <p id={`${name}-error`} role="alert" className="mt-1 text-xs text-red-500">
          {error}
        </p>
      )}
    </div>
  );
}

function Check({
  label,
  name,
  defaultChecked,
}: {
  label: string;
  name: string;
  defaultChecked: boolean;
}) {
  return (
    <label className="flex items-center gap-2 text-sm">
      <input
        type="checkbox"
        name={name}
        defaultChecked={defaultChecked}
        className="size-4 rounded border"
      />
      {label}
    </label>
  );
}
