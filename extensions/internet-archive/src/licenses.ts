export interface License {
  name: string;
  url: string;
}

export function creativeCommons(kind: "by" | "by-sa", version: string): License {
  return {
    name: `CC ${kind.toUpperCase()} ${version}`,
    url: `https://creativecommons.org/licenses/${kind}/${version}/`,
  };
}

export const PUBLIC_DOMAIN: License = {
  name: "Public domain",
  url: "https://creativecommons.org/publicdomain/mark/1.0/",
};

// Reads the license an uploader declared. Anything that restricts reuse, such as NC or ND, and
// anything unrecognized gives no license, so the item is not listed.
export function declaredLicense(licenseUrl: unknown): License | undefined {
  if (typeof licenseUrl !== "string") {
    return undefined;
  }
  const path = /^https?:\/\/creativecommons\.org\/(.+?)\/?$/.exec(licenseUrl)?.[1];
  if (path === "publicdomain/mark/1.0" || path === "licenses/publicdomain") {
    return PUBLIC_DOMAIN;
  }
  if (path === "publicdomain/zero/1.0") {
    return { name: "CC0 1.0", url: "https://creativecommons.org/publicdomain/zero/1.0/" };
  }
  const attribution = /^licenses\/(by|by-sa)\/(\d\.\d)(?:\/[a-z]+)?$/.exec(path ?? "");
  return attribution
    ? creativeCommons(attribution[1] as "by" | "by-sa", attribution[2])
    : undefined;
}
