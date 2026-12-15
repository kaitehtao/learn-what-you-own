import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";

export async function sha256(file) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest("hex");
}

export async function verifySql(file, markers, label) {
  const missing = new Set(markers);
  const overlap = Math.max(...markers.map(marker => marker.length)) - 1;
  let tail = "";
  for await (const chunk of createReadStream(file, { encoding: "utf8" })) {
    const text = tail + chunk;
    for (const marker of missing) if (text.includes(marker)) missing.delete(marker);
    if (!missing.size) return;
    tail = text.slice(-overlap);
  }
  throw new Error(label + " restore file is missing " + [...missing].join(", "));
}
