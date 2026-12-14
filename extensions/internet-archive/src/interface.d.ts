declare module "main" {
  export function source_collections(): I32;
  export function source_items(): I32;
  export function source_resolve(): I32;
}

declare module "extism:host" {
  interface user {
    http_get(ptr: I64): I64;
  }
}
