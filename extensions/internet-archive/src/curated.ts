import { creativeCommons, License, PUBLIC_DOMAIN } from "./licenses";

// Films checked by hand, so their license does not depend on what an uploader declared.
// The README records where each license comes from.
export interface CuratedFilm {
  id: string;
  title: string;
  year: number;
  license: License;
  credit: string;
  durationSeconds: number;
  file: string;
}

const US_PUBLIC_DOMAIN: License = { ...PUBLIC_DOMAIN, name: "Public domain in the United States" };

export const BLENDER_FILMS: CuratedFilm[] = [
  {
    id: "ElephantsDream",
    title: "Elephants Dream",
    year: 2006,
    license: creativeCommons("by", "2.5"),
    credit: "Blender Foundation",
    durationSeconds: 654,
    file: "ed_hd.mp4",
  },
  {
    id: "BigBuckBunny_124",
    title: "Big Buck Bunny",
    year: 2008,
    license: creativeCommons("by", "3.0"),
    credit: "Blender Foundation",
    durationSeconds: 596,
    file: "Content/big_buck_bunny_720p_surround.mp4",
  },
  {
    id: "Sintel",
    title: "Sintel",
    year: 2010,
    license: creativeCommons("by", "3.0"),
    credit: "Blender Foundation",
    durationSeconds: 888,
    file: "sintel-2048-stereo.mp4",
  },
  {
    id: "Tears-of-Steel",
    title: "Tears of Steel",
    year: 2012,
    license: creativeCommons("by", "3.0"),
    credit: "Blender Foundation",
    durationSeconds: 734,
    file: "tears_of_steel_720p.mp4",
  },
  {
    id: "CosmosLaundromatFirstCycle",
    title: "Cosmos Laundromat: First Cycle",
    year: 2015,
    license: creativeCommons("by", "3.0"),
    credit: "Blender Foundation",
    durationSeconds: 731,
    file: "Cosmos Laundromat - First Cycle (1080p).mp4",
  },
  {
    id: "sprite-fright",
    title: "Sprite Fright",
    year: 2021,
    license: creativeCommons("by", "4.0"),
    credit: "Blender Studio",
    durationSeconds: 630,
    file: "Sprite Fright - Open Movie by Blender Studio-804p.mp4",
  },
  {
    id: "wing_it",
    title: "Wing It!",
    year: 2023,
    license: creativeCommons("by", "4.0"),
    credit: "Blender Studio",
    durationSeconds: 238,
    file: "wing_it.mp4",
  },
];

export const CLASSIC_FILMS: CuratedFilm[] = [
  {
    id: "his_girl_friday",
    title: "His Girl Friday",
    year: 1940,
    license: US_PUBLIC_DOMAIN,
    credit: "Howard Hawks",
    durationSeconds: 5504,
    file: "his_girl_friday.mp4",
  },
  {
    id: "house_on_haunted_hill_ipod",
    title: "House on Haunted Hill",
    year: 1959,
    license: US_PUBLIC_DOMAIN,
    credit: "William Castle",
    durationSeconds: 4483,
    file: "house_on_haunted_hill.mp4",
  },
  {
    id: "TheLittleShopOfHorrors",
    title: "The Little Shop of Horrors",
    year: 1960,
    license: US_PUBLIC_DOMAIN,
    credit: "Roger Corman",
    durationSeconds: 2092,
    file: "The Little Shop of Horrors.mp4",
  },
  {
    id: "Night.Of.The.Living.Dead_1080p",
    title: "Night of the Living Dead",
    year: 1968,
    license: US_PUBLIC_DOMAIN,
    credit: "George A. Romero",
    durationSeconds: 5753,
    file: "NightOfTheLivingDead.mp4",
  },
];
