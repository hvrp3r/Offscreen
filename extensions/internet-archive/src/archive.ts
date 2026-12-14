import { getJson } from "./http";
import { declaredLicense, License } from "./licenses";

const SITE = "https://archive.org";
const PAGE_SIZE = 50;

// The United States protects a film for 95 years after its publication.
const LAST_PUBLIC_DOMAIN_YEAR = 1930;

// A collection of the Internet Archive, and what an item needs beyond a free license to be listed.
export interface ArchiveCollection {
  query: string;
  accepts(year: number | undefined): boolean;
}

export const SILENT_FILMS: ArchiveCollection = {
  query: `collection:silent_films AND year:[1888 TO ${LAST_PUBLIC_DOMAIN_YEAR}]`,
  accepts: (year) => year !== undefined && year <= LAST_PUBLIC_DOMAIN_YEAR,
};

export const PRELINGER: ArchiveCollection = {
  query: "collection:prelinger",
  accepts: () => true,
};

// The search API returns one value or a list for the same field, depending on the item.
type Field = string | number | string[] | undefined;

interface SearchDocument {
  identifier: string;
  title?: Field;
  year?: Field;
  creator?: Field;
  description?: Field;
  licenseurl?: Field;
}

interface Metadata {
  is_dark?: boolean;
  metadata?: {
    year?: Field;
    date?: Field;
    collection?: Field;
    licenseurl?: Field;
  };
  files?: ArchiveFile[];
}

interface ArchiveFile {
  name: string;
  format?: string;
  size?: string;
  private?: string;
}

export interface Film {
  id: string;
  title: string;
  license: License;
  year?: number;
  credit?: string;
  overview?: string;
  durationSeconds?: number;
  posterUrl: string;
  pageUrl: string;
}

export const posterUrl = (id: string) => `${SITE}/services/img/${encodeURIComponent(id)}`;

export const pageUrl = (id: string) => `${SITE}/details/${encodeURIComponent(id)}`;

export const downloadUrl = (id: string, file: string) =>
  `${SITE}/download/${encodeURIComponent(id)}/${file.split("/").map(encodeURIComponent).join("/")}`;

function first(field: Field): string | undefined {
  const value = Array.isArray(field) ? field[0] : field;
  return value === undefined ? undefined : String(value);
}

function toYear(field: Field): number | undefined {
  const year = parseInt(first(field) ?? "", 10);
  return Number.isNaN(year) ? undefined : year;
}

function plainText(field: Field): string | undefined {
  const text = first(field)
    ?.replace(/<[^>]*>/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  return text ? text.slice(0, 500) : undefined;
}

export function search(collection: ArchiveCollection, page: number) {
  const query = `${collection.query} AND mediatype:movies AND licenseurl:*publicdomain*`;
  const fields = ["identifier", "title", "year", "creator", "description", "licenseurl"]
    .map((field) => `&fl[]=${field}`)
    .join("");
  const { response } = getJson<{ response: { numFound: number; docs: SearchDocument[] } }>(
    `${SITE}/advancedsearch.php?q=${encodeURIComponent(query)}${fields}` +
      `&sort[]=${encodeURIComponent("downloads desc")}&rows=${PAGE_SIZE}&page=${page}&output=json`,
  );

  const films: Film[] = [];
  for (const document of response.docs) {
    const license = declaredLicense(first(document.licenseurl));
    const year = toYear(document.year);
    if (license && collection.accepts(year)) {
      films.push({
        id: document.identifier,
        title: first(document.title) ?? document.identifier,
        license,
        year,
        credit: first(document.creator),
        overview: plainText(document.description),
        posterUrl: posterUrl(document.identifier),
        pageUrl: pageUrl(document.identifier),
      });
    }
  }

  return { films, hasMore: page * PAGE_SIZE < response.numFound };
}

const VIDEO_FORMATS = ["h.264", "MPEG4", "h.264 IA", "512Kb MPEG4"];

// Checks the item again: the identifier comes from the caller, not from a listing.
export function videoFile(id: string, collections: Record<string, ArchiveCollection>): string {
  const item = getJson<Metadata>(`${SITE}/metadata/${encodeURIComponent(id)}`);
  const metadata = item.metadata;
  const memberships = ([] as string[]).concat((metadata?.collection as string[] | string) ?? []);
  const year = toYear(metadata?.year ?? metadata?.date);
  const listed =
    !item.is_dark &&
    declaredLicense(first(metadata?.licenseurl)) !== undefined &&
    memberships.some(
      (name) =>
        Object.prototype.hasOwnProperty.call(collections, name) && collections[name].accepts(year),
    );
  if (!listed) {
    throw new Error("This film is not part of the catalog.");
  }

  const videos = (item.files ?? [])
    .filter((file) => file.private !== "true" && VIDEO_FORMATS.includes(file.format ?? ""))
    .sort(
      (a, b) =>
        VIDEO_FORMATS.indexOf(a.format!) - VIDEO_FORMATS.indexOf(b.format!) ||
        Number(b.size ?? 0) - Number(a.size ?? 0),
    );
  if (videos.length === 0) {
    throw new Error("This film has no playable file.");
  }
  return videos[0].name;
}
