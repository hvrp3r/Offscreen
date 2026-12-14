import {
  ArchiveCollection,
  downloadUrl,
  pageUrl,
  posterUrl,
  PRELINGER,
  search,
  SILENT_FILMS,
  videoFile,
} from "./archive";
import { BLENDER_FILMS, CLASSIC_FILMS, CuratedFilm } from "./curated";

const CURATED: Record<string, CuratedFilm[]> = {
  blender: BLENDER_FILMS,
  classics: CLASSIC_FILMS,
};

// Keyed by the name of the collection on the Internet Archive.
const SEARCHED: Record<string, ArchiveCollection> = {
  silent_films: SILENT_FILMS,
  prelinger: PRELINGER,
};

const COLLECTIONS = [
  {
    id: "blender",
    title: "Blender open movies",
    description: "Short films made with Blender and released under Creative Commons licenses.",
  },
  {
    id: "classics",
    title: "Public domain classics",
    description: "Feature films that are in the public domain in the United States.",
  },
  {
    id: "silent_films",
    title: "Silent era",
    description: "Silent films that are in the public domain in the United States by age.",
  },
  {
    id: "prelinger",
    title: "Prelinger Archives",
    description: "Educational, industrial and advertising films of the twentieth century.",
  },
];

function reply(value: unknown): void {
  Host.outputString(JSON.stringify(value));
}

function listCurated(films: CuratedFilm[]) {
  return films.map(({ file, ...film }) => ({
    ...film,
    posterUrl: posterUrl(film.id),
    pageUrl: pageUrl(film.id),
  }));
}

function source_collections(): void {
  reply({ collections: COLLECTIONS });
}

function source_items(): void {
  const { collectionId, cursor } = JSON.parse(Host.inputString());
  if (Object.prototype.hasOwnProperty.call(CURATED, collectionId)) {
    reply({ items: listCurated(CURATED[collectionId]) });
    return;
  }
  if (!Object.prototype.hasOwnProperty.call(SEARCHED, collectionId)) {
    throw new Error("Unknown collection.");
  }

  const page = cursor === undefined ? 1 : Number(cursor);
  if (!Number.isInteger(page) || page < 1 || page > 1000) {
    throw new Error("Unknown page.");
  }
  const { films, hasMore } = search(SEARCHED[collectionId], page);
  reply({ items: films, nextCursor: hasMore ? String(page + 1) : undefined });
}

function source_resolve(): void {
  const { itemId } = JSON.parse(Host.inputString());
  if (typeof itemId !== "string" || !/^[A-Za-z0-9._-]{1,100}$/.test(itemId)) {
    throw new Error("Unknown film.");
  }

  const curated = [...BLENDER_FILMS, ...CLASSIC_FILMS].find((film) => film.id === itemId);
  const file = curated?.file ?? videoFile(itemId, SEARCHED);
  reply({ url: downloadUrl(itemId, file), mimeType: "video/mp4" });
}

module.exports = { source_collections, source_items, source_resolve };
