import { describe, expect, it } from 'vitest';

import { buildIndex, fold, search, stripArticle, tokenize, tokenizeQuery } from './register-search';
import type { RegisterRow } from './register-search';

/**
 * These cases are not invented. Every failing one is a query measured against the real
 * 24,686-row register that returned nothing, and each is a way an Egyptian pharmacist
 * would plausibly type a medicine.
 */
const REGISTER: RegisterRow[] = [
  { nameEn: 'BRUFEN 200 MG 30 TABS.', nameAr: 'بروفين', generic: 'IBUPROFEN', manufacturer: 'GSK', drugClass: 'NSAID', route: 'ORAL', priceEgp: 25 },
  { nameEn: 'BRUFEN 400 MG 20 TABS.', nameAr: 'بروفين 400', generic: 'IBUPROFEN', manufacturer: 'GSK', drugClass: 'NSAID', route: 'ORAL', priceEgp: 30 },
  { nameEn: 'ABIMOL 500 MG 20 TAB.', nameAr: 'أبيمول', generic: 'PARACETAMOL(ACETAMINOPHEN)', manufacturer: 'EIPICO', drugClass: 'ANALGESIC', route: 'ORAL', priceEgp: 15 },
  { nameEn: 'AUGMENTIN 625 MG 21 TABS.', nameAr: 'أوجمنتين', generic: 'AMOXICILLIN+CLAVULANIC ACID', manufacturer: 'GSK', drugClass: 'ANTIBIOTIC', route: 'ORAL', priceEgp: 180 },
  { nameEn: 'PANADOL 500 MG 20 TABS.', nameAr: 'بانادول', generic: 'PARACETAMOL(ACETAMINOPHEN)', manufacturer: 'GSK', drugClass: 'ANALGESIC', route: 'ORAL', priceEgp: 20 },
  { nameEn: 'VOLTAREN 1% EMULGEL', nameAr: 'فولتارين', generic: 'DICLOFENAC', manufacturer: 'NOVARTIS', drugClass: 'NSAID', route: 'TOPICAL', priceEgp: 60 },
  { nameEn: 'CONGESTAL 20 CAPS', nameAr: 'كونجيستال', generic: 'PARACETAMOL+PHENYLEPHRINE', manufacturer: 'BAYER', drugClass: 'COLD', route: 'ORAL', priceEgp: 35 },
  // A product whose name *is* the query and products whose names merely start with it.
  { nameEn: 'EMUX CREAM 50 GM', nameAr: 'إموكس', generic: 'EMU OIL+MENTHOL', manufacturer: 'AMOUN', drugClass: 'TOPICAL', route: 'TOPICAL', priceEgp: 40 },
  { nameEn: 'AMOXIL 500 MG 20 CAPS.', nameAr: 'اموكسيل', generic: 'AMOXICILLIN', manufacturer: 'GSK', drugClass: 'ANTIBIOTIC', route: 'ORAL', priceEgp: 90 },
  // Two edits from فولترين. Real row from the register, and the distractor that used
  // to outrank VOLTAREN because every fuzzy hit was scored the same.
  { nameEn: 'ALSOTRIN 60 MG 20 CAPS.', nameAr: 'ألسوترين', generic: 'ALVERINE CITRATE', manufacturer: 'DEBEIKY', drugClass: 'ANTISPASMODIC', route: 'ORAL', priceEgp: 22 },
  // Same brand and strength, different pack size: only the pack number separates them.
  { nameEn: 'PANADOL ADVANCE 500 MG 24 F.C.TABS.', nameAr: 'بانادول أدفانسي', generic: 'PARACETAMOL(ACETAMINOPHEN)', manufacturer: 'GSK', drugClass: 'ANALGESIC', route: 'ORAL', priceEgp: 45 },
  { nameEn: 'PANADOL ADVANCE 500 MG 48 F.C.TABS.', nameAr: 'بانادول أدفانسي', generic: 'PARACETAMOL(ACETAMINOPHEN)', manufacturer: 'GSK', drugClass: 'ANALGESIC', route: 'ORAL', priceEgp: 80 },
  { nameEn: 'AHMED PHARMA 10 TABS.', nameAr: 'أحمد فارما', generic: 'PARACETAMOL', manufacturer: 'EIPICO', drugClass: 'ANALGESIC', route: 'ORAL', priceEgp: 10 },
];

const index = buildIndex(REGISTER);
const names = (q: string) => search(index, q).map((h) => h.row.nameAr);

describe('fold', () => {
  it('collapses the orthographic variants that differ between the register and typing', () => {
    expect(fold('أحمد')).toBe('احمد');
    expect(fold('إسبرين')).toBe('اسبرين');
    expect(fold('آمن')).toBe('امن');
    expect(fold('مُحَمَّد')).toBe('محمد');
    expect(fold('كــتاب')).toBe('كتاب');
  });

  it('leaves text that is already folded alone', () => {
    expect(fold('بروفين')).toBe('بروفين');
    expect(fold('BRUFEN')).toBe('brufen');
  });
});

describe('stripArticle', () => {
  it('removes the definite article', () => {
    expect(stripArticle('البروفين')).toBe('بروفين');
    expect(stripArticle('البنادول')).toBe('بنادول');
  });

  it('keeps a token that would be too short without it', () => {
    // Guarded on length: stripping "ال" from a 4-character token leaves 2, which is
    // shorter than any useful search term.
    expect(stripArticle('البر')).toBe('البر');
  });
});

describe('tokenize', () => {
  it('drops fragments too short to be meaningful', () => {
    expect(tokenize('بروفين 500')).toEqual(['بروفين', '500']);
    // Pack sizes are two digits and are the only thing separating two packs of the
    // same product, so they survive tokenising.
    expect(tokenize('Panadol Extra 20 mg')).toEqual(['panadol', 'extra', '20']);
  });
});

describe('tokenizeQuery', () => {
  it('keeps a one-letter word but not a one-digit number', () => {
    expect(tokenizeQuery('ب')).toEqual(['ب']);
    expect(tokenizeQuery('بروفين 5')).toEqual(['بروفين']);
    expect(tokenizeQuery('بروفين 400')).toEqual(['بروفين', '400']);
  });
});

describe('search', () => {
  it('finds a plain Arabic name', () => {
    expect(names('بروفين')).toContain('بروفين');
  });

  it('finds it with the definite article, which every speaker types and no register row carries', () => {
    // The regression this whole module exists for: 0 of 24,686 rows begin with ال.
    expect(names('البروفين')).toContain('بروفين');
  });

  it('finds it with a hamza the register does not use', () => {
    // The register row carries أحمد; the pharmacist types it without the hamza.
    expect(names('احمد')).toContain('أحمد فارما');
  });

  it('finds the British spelling the register does not use', () => {
    // The register says PARACETAMOL. Egypt says paracetamol. One edit apart, and it is
    // the word people type.
    const hits = search(index, 'pareacetamol');
    expect(hits.length).toBeGreaterThan(0);
    expect(hits[0].row.generic).toMatch(/PARACETAMOL/i);
  });

  it('recovers from a one-letter typo', () => {
    // بنادول for بانادول.
    expect(names('بنادول')).toContain('بانادول');
  });

  it('finds by generic composition when no brand contains the query', () => {
    const hits = search(index, 'ibuprofen');
    expect(hits.length).toBeGreaterThan(0);
    expect(hits.every((h) => /ibuprofen/i.test(h.row.generic))).toBe(true);
  });

  it('narrows by the strength in the query', () => {
    // Coverage scoring: "بروفين 400" should prefer the 400mg row, not the bare brand.
    expect(names('بروفين 400')[0]).toBe('بروفين 400');
  });

  it('finds by English brand name', () => {
    expect(names('voltaren')[0]).toBe('فولتارين');
  });

  it('returns nothing rather than everything for a query with no usable token', () => {
    expect(search(index, '   ')).toEqual([]);
    expect(search(index, 'zzzzqqqq')).toEqual([]);
  });

  it('suggests prefixes for a single letter, in both scripts', () => {
    // One letter used to be dropped by the tokeniser, so the first keystroke of every
    // search returned nothing.
    expect(names('ب')).toContain('بروفين');
    expect(names('v')).toContain('فولتارين');
    expect(names('a')).toContain('أبيمول');
    // Bounded, and prefix-only: a letter must not pull in fuzzy matches.
    expect(search(index, 'ب', { limit: 2 }).length).toBeLessThanOrEqual(2);
    expect(names('ب')).not.toContain('فولتارين');
  });

  it('does not fuzzy-match a two-letter token', () => {
    expect(search(index, 'بب')).toEqual([]);
  });

  it('keeps an exact name even when longer names start with the same letters', () => {
    // "اموكس" is EMUX and also the stem of اموكسيل; returning only the exact row hid
    // the longer matches, and prefix expansion must not push the exact row down.
    const hits = names('اموكس');
    expect(hits).toContain('إموكس');
    expect(hits).toContain('اموكسيل');
    expect(hits[0]).toBe('إموكس');
  });

  it('finds a transposed pair of letters', () => {
    // بورفين for بروفين: two edits under plain Levenshtein, one under a transposition.
    expect(names('بورفين')).toContain('بروفين');
  });

  it('ranks a one-edit typo above a two-edit one', () => {
    // فولترين -> فولتارين is one omission; -> ألسوترين (folded سوترين) is two.
    expect(names('فولترين')[0]).toBe('فولتارين');
    expect(names('فولترين')).toContain('ألسوترين');
  });

  it('uses an exact pack number to separate two packs of the same product', () => {
    expect(names('بنادول 500 24')[0]).toBe('بانادول أدفانسي');
    expect(search(index, 'بنادول 500 24')[0].row.nameEn).toContain('24');
    expect(search(index, 'بنادول 500 48')[0].row.nameEn).toContain('48');
  });

  it('never approximates a number', () => {
    // 410 is one edit from the 400mg pack. Matching it fuzzily would put a wrong
    // strength in front of the user, so "410" must narrow exactly as little as a
    // number that appears nowhere in the register.
    expect(search(index, 'بروفين 410')[0].score).toBe(search(index, 'بروفين 999')[0].score);
  });

  it('returns nothing for numeric-only or punctuation-only input', () => {
    // Numbers narrow a word query; on their own they match a slice of the register
    // and tell the user nothing.
    expect(search(index, '500')).toEqual([]);
    expect(search(index, '24')).toEqual([]);
    expect(search(index, '500 24')).toEqual([]);
    expect(search(index, '5')).toEqual([]);
    expect(search(index, '!!!')).toEqual([]);
  });

  it('ranks a single-ingredient product above a combination for a generic query', () => {
    // The bug this guards: "COUGSID PARACETAMOL CHILDREN" contains the word in its *brand*
    // name, and it used to outrank paracetamol itself. For somebody looking up a generic,
    // the composition is the answer and the brand is a naming coincidence.
    const hits = search(index, 'paracetamol');
    expect(hits[0].row.generic).toBe('PARACETAMOL(ACETAMINOPHEN)');
  });

  it('does not count a parenthetical synonym as a second ingredient', () => {
    // PARACETAMOL(ACETAMINOPHEN) is one ingredient. Counting the synonym made plain
    // paracetamol look like a combination product and halved its score against real
    // multi-ingredient remedies.
    const hits = search(index, 'paracetamol');
    const top = hits[0].row;
    expect(top.generic).not.toMatch(/\+/);
  });

  it('still finds a brand whose name only matches generically', () => {
    // Ranking generic above the brands must not break a brand search.
    expect(names('panadol')).toContain('بانادول');
    expect(names('voltaren')).toContain('فولتارين');
  });

  it('respects the limit', () => {
    expect(search(index, 'panadol', { limit: 1 })).toHaveLength(1);
  });

  it('collapses the same product listed twice', () => {
    const duplicated = buildIndex([...REGISTER, REGISTER[0]]);
    const hits = search(duplicated, 'بروفين');
    // Identical row: collapsed to one suggestion by nameEn+manufacturer.
    expect(hits.filter((h) => h.row.nameEn === REGISTER[0].nameEn)).toHaveLength(1);
  });
});