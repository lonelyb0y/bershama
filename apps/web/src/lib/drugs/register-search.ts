/**
 * Search over the Egyptian drug register.
 *
 * Extracted from the API route so it can be tested without a server, and because the
 * first version of this logic was wrong in ways only real data revealed.
 *
 * ── why not substring matching ────────────────────────────────────────────────────
 *
 * The obvious implementation -- lowercase both sides, `indexOf` -- was tried and is not
 * good enough for Arabic drug names. Measured against the register (24,686 rows):
 *
 *   "بروفين"   -> 45 hits    the name is there
 *   "البروفين" -> 0 hits     the definite article
 *   "pareacetamol" -> 0 hits  the register spells it PARACETAMOL
 *
 * The article is the killer. **Zero** register rows begin with `ال`, because brand names
 * are written in their citation form, while essentially every Egyptian speaker types the
 * article. So the single most natural way to type any medicine returns nothing, and the
 * feature reads as broken rather than as incomplete.
 *
 * ── what this does instead ────────────────────────────────────────────────────────
 *
 * 1. Folds orthographic variants (hamza, alef, ya, ta marbuta, harakat, tatweel). The
 *    register and a human disagree about these constantly and neither is wrong.
 * 2. Strips the definite article from every token, on both sides.
 * 3. Matches **token by token**, so "بروفين 500" finds the 500mg pack and a query that is
 *    a substring of a longer word does not score as highly as a real word.
 * 4. Falls back to fuzzy matching ranked by edit distance (adjacent swaps count as one
 *    edit), which is what catches the typos and transliteration drift (`أوجمنتين` vs
 *    `أوجمينتين`, `بنادول` vs `بانادول`) that substring matching cannot see at all.
 *
 * ── an index, because the fuzzy fallback has to be cheap ──────────────────────────
 *
 * Fuzzy distance against every token of 24,686 rows on every keystroke is far too slow.
 * So the register is tokenised once and inverted into prefix-keyed buckets at load. The
 * fallback then compares against *unique* tokens rather than every token occurrence,
 * which is roughly a third fewer comparisons and, more importantly, is a set of strings
 * rather than 100,000 of them.
 */

/** One row of the register, in the positional layout the build script writes. */
export interface RegisterRow {
  nameEn: string;
  nameAr: string;
  generic: string;
  manufacturer: string;
  drugClass: string;
  route: string;
  priceEgp: number | null;
}

/**
 * Where a match was found, and how much that is worth.
 *
 * `generic` outranks the brand names on purpose. Measured against the register, weighting
 * them equally put "COUGSID PARACETAMOL CHILDREN" above paracetamol for a search of
 * "paracetamol": the cold remedy contains the word in its *brand* name, while the real
 * paracetamol contains it in its *composition*. For somebody looking up a generic, the
 * composition is the answer and the brand is a coincidence of naming.
 *
 * Arabic still leads on ties -- it is what makes this register worth having, and the
 * pharmacist typing "بروفين" wants the brand.
 */
export type Field = 'ar' | 'en' | 'generic';

const FIELD_WEIGHT: Record<Field, number> = { ar: 1.15, en: 1, generic: 1.6 };

/** Tokens shorter than this are dropped: "5", "و", "2" match half the register. */
const MIN_TOKEN = 3;

/** A strength or pack size: matched exactly, never approximated. */
function isNumeric(token: string): boolean {
  return /^\d+$/.test(token);
}

/**
 * Index tokens: words of three characters, and numbers of at least two digits.
 *
 * The two-digit case is pack size. `PANADOL 500 MG 24` and `... 48` differ only in
 * that number, so dropping it made the two packs indistinguishable.
 */
function indexable(token: string): boolean {
  return token.length >= MIN_TOKEN || (isNumeric(token) && token.length >= 2);
}

/**
 * Fold spelling variants that carry no meaning for identity.
 *
 * Written as literal characters rather than `\u` escapes because a character class of
 * escapes is unreviewable, and these are the exact letters that differ between the
 * register and ordinary typing.
 */
export function fold(value: string): string {
  return value
    .toLowerCase()
    .replace(/[أإآٱ]/g, 'ا') // أ إ آ ٱ -> ا
    .replace(/[ىی]/g, 'ي') // ى ی -> ي
    .replace(/ؤ/g, 'و') // ؤ -> و
    .replace(/ئ/g, 'ي') // ئ -> ي
    .replace(/ة/g, 'ه') // ة -> ه
    .replace(/[ً-ْٰـ]/g, '') // harakat, superscript alef, tatweel
    .replace(/[‐-―]/g, '-') // unicode dashes -> hyphen
    .replace(/[^\p{L}\p{N}\-]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

/**
 * Drop the definite article from a token.
 *
 * `البروفين` -> `بروفين`. Guarded on length, because Arabic has real words beginning
 * with the same letters -- `الله`, and more to the point drug names like `الثيراكين`
 * where the article is arguably part of the brand. Only strip when enough survives for
 * the result to still be a usable search term.
 */
export function stripArticle(token: string): string {
  if (token.length <= MIN_TOKEN + 1 || !token.startsWith('ال')) return token;
  // Enough survives by the guard above, so no second length check is needed.
  return token.slice(2);
}

/** Split folded text into searchable tokens. */
export function tokenize(value: string): string[] {
  return fold(value)
    .split(' ')
    .map(stripArticle)
    .filter(indexable);
}

/**
 * Split a query into searchable tokens.
 *
 * One letter is enough to start a prefix search -- the first keystroke of every
 * search used to return nothing -- but a lone digit is not, because "5" would list a
 * slice of the register. Numbers of two digits survive so they can filter a word query.
 */
export function tokenizeQuery(value: string): string[] {
  return fold(value)
    .split(' ')
    .map(stripArticle)
    .filter((t) => (isNumeric(t) ? t.length >= 2 : /\p{L}/u.test(t)));
}

/**
 * `token -> rowIndex -> weight`, where the weight is the best field that produced the
 * token.
 *
 * The first version stored a row list plus a parallel list of fields, which cannot work:
 * a token can appear in a row's Arabic name *and* its generic composition, and a row's
 * position in the bucket's array has nothing to do with which field matched it. Keyed by
 * row index, the best weight wins and the double-count disappears.
 */
type Bucket = Map<number, number>;

export interface RegisterIndex {
  buckets: Map<string, Bucket>;
  rows: RegisterRow[];
  /** Unique tokens, sorted. Prefix lookups walk this rather than the whole key space. */
  keys: string[];
}

export interface SearchOptions {
  limit?: number;
}

export function buildIndex(rows: RegisterRow[]): RegisterIndex {
  const buckets = new Map<string, Bucket>();
  // How many ingredients each row's generic composition lists. This is the difference
  // between "paracetamol" and "paracetamol + phenylephrine + chlorpheniramine", and for
  // somebody looking up a generic it is the whole answer.
  const genericWidth = new Map<number, number>();

  rows.forEach((row, rowIndex) => {
    const fields: Array<[Field, string]> = [
      ['ar', row.nameAr],
      ['en', row.nameEn],
      ['generic', row.generic],
    ];
    // Parenthetical content is a synonym, not a second ingredient. Counting
    // "PARACETAMOL(ACETAMINOPHEN)" as two made plain paracetamol look like a combination
    // product and halved its score against real multi-ingredient remedies.
    const ingredients = row.generic.replace(/\([^)]*\)/g, ' ');
    genericWidth.set(rowIndex, Math.max(1, tokenize(ingredients).length));

    for (const [field, text] of fields) {
      for (const token of tokenize(text)) {
        let bucket = buckets.get(token);
        if (!bucket) {
          bucket = new Map();
          buckets.set(token, bucket);
        }
        // A generic match on a combination product is a weaker answer than the same
        // match on the single-ingredient product, and the two are otherwise tied. Without
        // this, searching "paracetamol" returns a cold remedy above paracetamol.
        const width = field === 'generic' ? genericWidth.get(rowIndex) ?? 1 : 1;
        const weight = FIELD_WEIGHT[field] * (field === 'generic' ? 2 / (1 + width) : 1);
        const existing = bucket.get(rowIndex);
        if (existing === undefined || weight > existing) bucket.set(rowIndex, weight);
      }
    }
  });

  return { buckets, rows, keys: [...buckets.keys()].sort() };
}

export interface SearchHit {
  row: RegisterRow;
  score: number;
}

/**
 * True when `a` and `b` differ by exactly one insertion, deletion, substitution or
 * adjacent swap.
 *
 * This is the common case for a typo and it is linear with no allocation, which keeps
 * one-edit fuzzy search as cheap as the prefix path.
 */
function oneEditApart(a: string, b: string): boolean {
  if (a.length === b.length) {
    let first = -1;
    for (let i = 0; i < a.length; i += 1) {
      if (a[i] === b[i]) continue;
      if (first !== -1) {
        // A second mismatch is only allowed as the other half of a swap.
        return (
          first === i - 1 &&
          a[first] === b[i] &&
          a[i] === b[first] &&
          a.slice(i + 1) === b.slice(i + 1)
        );
      }
      first = i;
    }
    return first !== -1;
  }
  if (Math.abs(a.length - b.length) !== 1) return false;
  const short = a.length < b.length ? a : b;
  const long = a.length < b.length ? b : a;
  let i = 0;
  while (i < short.length && short[i] === long[i]) i += 1;
  for (; i < short.length; i += 1) if (short[i] !== long[i + 1]) return false;
  return true;
}

/**
 * Optimal-string-alignment distance, or `limit + 1` once the pair is further apart
 * than that.
 *
 * A swapped pair counts as one edit. That is the commonest typo in both scripts --
 * `بورفين` for `بروفين` -- and plain Levenshtein scores it as two, so it was never
 * found. No early abort on a row minimum: a transposition reads a row two back, so a
 * cut-off row is not proof the answer is out of range.
 */
function boundedDistance(a: string, b: string, limit: number): number {
  if (a === b) return 0;
  if (Math.abs(a.length - b.length) > limit) return limit + 1;
  if (limit === 1) return oneEditApart(a, b) ? 1 : limit + 1;

  let twoBack: number[] | null = null;
  const width = b.length + 1;
  let previous = new Array<number>(width);
  for (let j = 0; j < width; j += 1) previous[j] = j;
  for (let i = 1; i <= a.length; i += 1) {
    const current = new Array<number>(width);
    current[0] = i;
    for (let j = 1; j < width; j += 1) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      let value = Math.min(current[j - 1] + 1, previous[j] + 1, previous[j - 1] + cost);
      if (twoBack && i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        value = Math.min(value, twoBack[j - 2] + 1);
      }
      current[j] = value;
    }
    twoBack = previous;
    previous = current;
  }
  return previous[b.length] <= limit ? previous[b.length] : limit + 1;
}

/**
 * Tokens within `limit` edits of `token`, with the distance that got them there,
 * restricted to a sensible length band so the comparison set stays small. Without the
 * band this is O(unique tokens) with a full distance computation for each, on every
 * keystroke of a typo.
 */
function fuzzyTokens(
  index: RegisterIndex,
  token: string,
  limit: number,
): Array<{ key: string; distance: number }> {
  const found: Array<{ key: string; distance: number }> = [];
  for (const key of index.keys) {
    if (Math.abs(key.length - token.length) > limit) continue;
    const distance = boundedDistance(token, key, limit);
    if (distance <= limit) found.push({ key, distance });
  }
  return found;
}

/**
 * How many edits a token of this length may have.
 *
 * One edit for short tokens, two for longer ones -- which is not arbitrary: an extra or
 * missing character in a five-letter word is usually a different word, while in a
 * twelve-letter one it is usually a typo. The alternative, a flat limit of one, silently
 * misses the longer misspellings; a flat two, invents matches nobody typed.
 */
function distanceFor(token: string): number {
  return token.length >= 7 ? 2 : 1;
}

/** Tokens starting with `prefix`, from the sorted key list. */
function prefixTokens(index: RegisterIndex, prefix: string): string[] {
  // Binary search to the first candidate, so an Arabic one-letter query does not walk
  // every Latin key before reaching its own alphabet.
  let low = 0;
  let high = index.keys.length;
  while (low < high) {
    const mid = (low + high) >> 1;
    if (index.keys[mid] < prefix) low = mid + 1;
    else high = mid;
  }
  const out: string[] = [];
  for (let i = low; i < index.keys.length && index.keys[i].startsWith(prefix); i += 1) {
    out.push(index.keys[i]);
  }
  return out;
}

/** A prefix hit is a deliberate abbreviation, worth slightly less than an exact word. */
const PREFIX_WEIGHT = 0.9;

/** A fuzzy hit is a suggestion; the closer the typo, the stronger the claim. */
function fuzzyWeight(distance: number): number {
  return distance === 1 ? 0.5 : 0.3;
}

export function search(
  index: RegisterIndex,
  query: string,
  { limit = 20 }: SearchOptions = {},
): SearchHit[] {
  // Deduped: repeating a token used to repeat its whole prefix expansion, and the
  // expansion is linear in the register rather than bounded by `limit`.
  const tokens = [...new Set(tokenizeQuery(query))];
  // Numbers narrow a word query; on their own they match a slice of the register and
  // tell the user nothing.
  if (!tokens.some((t) => /\p{L}/u.test(t))) return [];

  // Row index -> token -> best weight. Keyed by token so an exact match and a prefix
  // match for the same query token cannot add up: the row keeps the stronger claim.
  const contributions = new Map<number, Map<string, number>>();
  // Token -> the row indices it matched, so coverage is computed from the *best*
  // interpretation of each token rather than counting a token twice if it matched
  // both by prefix and fuzzily.
  const perToken = new Map<string, Set<number>>();

  const add = (token: string, rowIndex: number, weight: number) => {
    let byToken = contributions.get(rowIndex);
    if (!byToken) {
      byToken = new Map();
      contributions.set(rowIndex, byToken);
    }
    const previous = byToken.get(token) ?? 0;
    if (weight > previous) byToken.set(token, weight);
    let set = perToken.get(token);
    if (!set) {
      set = new Set();
      perToken.set(token, set);
    }
    set.add(rowIndex);
  };

  const accumulate = (token: string, fuzzy: boolean) => {
    const direct = index.buckets.get(token);
    if (direct) {
      for (const [rowIndex, weight] of direct) add(token, rowIndex, weight);
    }

    // A strength or pack number is a filter, not a word: exact or nothing.
    if (isNumeric(token)) return;

    // Prefix expansion still runs when the exact token exists. "اموكس" is both a
    // product and the stem of longer names; returning early hid the longer ones. The
    // exact row keeps full weight, so prefixes never displace it.
    for (const key of prefixTokens(index, token)) {
      if (key === token) continue;
      const bucket = index.buckets.get(key);
      if (!bucket) continue;
      for (const [rowIndex, weight] of bucket) add(token, rowIndex, weight * PREFIX_WEIGHT);
    }
    if (perToken.get(token)?.size) return;

    // One and two letters are suggestions from a prefix, never fuzzy matches.
    if (!fuzzy || token.length < MIN_TOKEN) return;
    for (const { key, distance } of fuzzyTokens(index, token, distanceFor(token))) {
      const bucket = index.buckets.get(key);
      if (!bucket) continue;
      for (const [rowIndex, weight] of bucket) {
        add(token, rowIndex, weight * fuzzyWeight(distance));
      }
    }
  };

  for (const token of tokens) accumulate(token, false);
  // Only fall back for the tokens that found nothing. A query with one typo in it should
  // still be led by its correctly-spelled tokens.
  for (const token of tokens) if (!perToken.has(token)) accumulate(token, true);

  // Coverage: a row matching every query token beats one matching some of them, which is
  // what separates "بروفين 400" the pack from "بروفين" in general.
  const hits: SearchHit[] = [];
  for (const [rowIndex, byToken] of contributions) {
    let raw = 0;
    for (const weight of byToken.values()) raw += weight;
    let matched = 0;
    for (const set of perToken.values()) if (set.has(rowIndex)) matched += 1;
    hits.push({ row: index.rows[rowIndex], score: raw * (matched / tokens.length) });
  }

  hits.sort((a, b) => b.score - a.score);

  const seen = new Set<string>();
  const out: SearchHit[] = [];
  for (const hit of hits) {
    const key = `${hit.row.nameEn}|${hit.row.manufacturer}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(hit);
    if (out.length >= limit) break;
  }
  return out;
}