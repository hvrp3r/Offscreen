// The parts of the Extism JavaScript runtime that this extension uses.
declare const Host: {
  inputString(): string;
  outputString(value: string): void;
  getFunctions(): { http_get(offset: number): number };
};

declare const Memory: {
  fromString(value: string): { offset: number };
  find(offset: number): { readString(): string };
};

declare const module: { exports: Record<string, () => void> };
