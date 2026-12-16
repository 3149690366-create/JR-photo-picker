import {createHash} from 'node:crypto';
import {mkdir, readFile, readdir, writeFile} from 'node:fs/promises';

const source = new URL('./site/', import.meta.url);
const output = new URL('./dist/', import.meta.url);
const worker = await readFile(new URL('./sw.template.js', import.meta.url), 'utf8');
const hash = createHash('sha256').update(worker);
const assets = (await readdir(source)).sort();
await mkdir(output, {recursive: true});
for (const name of assets) {
  const content = await readFile(new URL(name, source));
  hash.update(name).update(content);
  await writeFile(new URL(name, output), content);
}
const release = hash.digest('hex').slice(0, 16);
await writeFile(new URL('sw.js', output), worker.replace('__RELEASE__', release));
console.log(`JR挑片铺 PWA · ${release}`);
