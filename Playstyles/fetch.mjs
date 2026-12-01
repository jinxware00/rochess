import { spawn } from 'node:child_process';
import { mkdir, readFile, rename, rm, stat, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

const sources = JSON.parse(await readFile(new URL('./sources.json', import.meta.url), 'utf8'));
const data = new URL('./.data/', import.meta.url);
await mkdir(data, { recursive: true });
const args = process.argv.slice(2);
const only = args.filter(arg => !arg.startsWith('--'));
const refresh = args.includes('--refresh');

function transfer(url, path) {
    const command = process.platform === 'win32' ? 'curl.exe' : 'curl';
    const flags = [
        '--fail', '--location', '--silent', '--show-error', '--compressed',
        '--max-time', '35', '--retry', '1', '--user-agent', 'RoChess public study project',
        '--output', path, url,
    ];
    return new Promise((resolve, reject) => {
        const child = spawn(command, flags, { stdio: ['ignore', 'ignore', 'pipe'] });
        let details = '';
        child.stderr.setEncoding('utf8').on('data', chunk => { details += chunk; });
        child.on('error', reject);
        child.on('close', code => code === 0 ? resolve() : reject(new Error(details.trim() || 'curl failed')));
    });
}

async function cached(url, path, update = false) {
    if (!update && (await stat(path).catch(() => null))?.size > 0) return;
    const pending = path + '.download';
    try {
        await transfer(url, pending);
        await rename(pending, path);
    } finally {
        await rm(pending, { force: true });
    }
}

async function collect(id, source) {
    const { fileURLToPath } = await import('node:url');
    const folder = join(fileURLToPath(data), id);
    await mkdir(folder, { recursive: true });
    const downloaded = [];
    const missing = [];
    async function save(url, name, update) {
        try {
            await cached(url, join(folder, name), update);
            downloaded.push({ url, file: name });
        } catch (error) {
            missing.push({ url, reason: error.message });
        }
    }
    if (source.archive) {
        await save('https://www.pgnmentor.com/players/' + source.archive + '.zip', 'master.zip', refresh);
    }
    if (source.chesscom) {
        const root = 'https://api.chess.com/pub/player/' + source.chesscom + '/games/';
        const archivePath = join(folder, 'archives.json');
        try {
            await cached(root + 'archives', archivePath, refresh);
            const archives = JSON.parse(await readFile(archivePath, 'utf8')).archives;
            if (!Array.isArray(archives)) throw new Error('Archive list missing');
            for (let index = 0; index < archives.length; index++) {
                const url = archives[index];
                if (typeof url !== 'string' || !url.startsWith(root)) continue;
                const date = url.slice(root.length);
                if (!/^\d{4}\/\d{2}$/.test(date)) continue;
                await save(url + '/pgn', 'chesscom-' + date.replace('/', '-') + '.pgn', refresh && index >= archives.length - 1);
                if ((index + 1) % 20 === 0) console.log(id + ': checked ' + (index + 1) + '/' + archives.length + ' monthly archives');
            }
        } catch (error) {
            missing.push({ url: root + 'archives', reason: error.message });
        }
    }
    await writeFile(join(folder, 'manifest.json'), JSON.stringify({ downloaded, missing }, null, 2) + '\n');
    console.log(id + ': ' + downloaded.length + ' archives available, ' + missing.length + ' unavailable');
    for (const entry of missing) console.error(entry.url + ' ' + entry.reason);
    return missing.length;
}

const selected = only.length ? only : Object.keys(sources);
let missing = 0;
for (const id of selected) {
    if (!sources[id]) throw new Error('Unknown profile ' + id);
    missing += await collect(id, sources[id]);
}
if (missing) process.exitCode = 1;
