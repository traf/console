// Puts the web app together: its own files, and the fonts the Mac app has.
import { cp, mkdir, rm } from "node:fs/promises";

const at = (path) => new URL(path, import.meta.url);

await rm(at("dist"), { recursive: true, force: true });
await cp(at("web"), at("dist"), { recursive: true });
await mkdir(at("dist/fonts"));
for (const font of ["Geist", "GeistMono"]) {
  await cp(at(`../mac/Resources/Fonts/${font}.ttf`), at(`dist/fonts/${font}.ttf`));
}
await cp(at("../mac/Resources/Fonts/OFL.txt"), at("dist/fonts/OFL.txt"));
