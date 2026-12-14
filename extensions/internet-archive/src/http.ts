interface HostResponse {
  status?: number;
  body?: string;
  error?: string;
}

export function getJson<T>(url: string): T {
  const request = Memory.fromString(JSON.stringify({ url }));
  const offset = Host.getFunctions().http_get(request.offset);
  const response: HostResponse = JSON.parse(Memory.find(offset).readString());
  if (response.error !== undefined) {
    throw new Error(`The Internet Archive cannot be reached: ${response.error}`);
  }
  if (response.status !== 200 || response.body === undefined) {
    throw new Error(`The Internet Archive answered HTTP ${response.status}.`);
  }
  return JSON.parse(response.body);
}
