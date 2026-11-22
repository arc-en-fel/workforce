import { execFile } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { mkdir, mkdtemp, realpath, writeFile, unlink } from 'node:fs/promises';
import { createServer } from 'node:net';
import { dirname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import pg from 'pg';
import { validateServer } from './validate-server.mjs';

const execute = promisify(execFile);
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const binaryDirectory = process.env.PG_BIN ?? join(root, '.tools/postgres17/pgsql/bin');
const executable = (name) => join(binaryDirectory, process.platform === 'win32' ? `${name}.exe` : name);
const options = { windowsHide: true, timeout: 60000, maxBuffer: 1024 * 1024 };
let runDirectory;
let dataDirectory;
let started = false;

async function unusedPort() {
  const socket = createServer();
  await new Promise((accept, reject) => {
    socket.once('error', reject);
    socket.listen(0, '127.0.0.1', accept);
  });
  const port = socket.address().port;
  await new Promise((accept) => socket.close(accept));
  return port;
}

try {
  const version = await execute(executable('postgres'), ['--version'], options);
  if (!/PostgreSQL\) 17\./.test(version.stdout)) throw new Error('PG_BIN must contain PostgreSQL 17 binaries');
  const scratch = join(root, '.tools/pg-tests');
  await mkdir(scratch, { recursive: true });
  if (!(await realpath(scratch)).startsWith((await realpath(root)) + sep)) {
    throw new Error('Test runtime must stay inside the workspace');
  }
  runDirectory = await mkdtemp(join(scratch, 'native-'));
  dataDirectory = join(runDirectory, 'data');
  const passwordFile = join(runDirectory, 'init-password');
  const password = randomBytes(32).toString('hex');
  const port = await unusedPort();
  await writeFile(passwordFile, password, { mode: 0o600 });
  try {
    await execute(executable('initdb'), ['-D', dataDirectory, '-U', 'postgres',
      '--auth=scram-sha-256', '--encoding=UTF8', '--locale=C', `--pwfile=${passwordFile}`], options);
  } finally {
    // This is the single temporary credential file created immediately above.
    await unlink(passwordFile);
  }
  await execute(executable('pg_ctl'), ['-D', dataDirectory, '-l', join(runDirectory, 'server.log'),
    '-o', `-h 127.0.0.1 -p ${port}`, '-w', '-t', '30', 'start'], options);
  started = true;
  console.log(`Started isolated PostgreSQL 17 on loopback port ${port}.`);
  const configuration = { host: '127.0.0.1', port, user: 'postgres', password, connectionTimeoutMillis: 5000 };
  const maintenance = new pg.Client({ ...configuration, database: 'postgres' });
  await maintenance.connect();
  try {
    await maintenance.query('create database workforce_phase1_test');
  } finally {
    await maintenance.end();
  }
  await validateServer({ ...configuration, database: 'workforce_phase1_test' });
} catch (error) {
  console.error('Native validation failed:', error.message);
  if (error.stderr) console.error(error.stderr);
  process.exitCode = 1;
} finally {
  if (started) {
    try {
      await execute(executable('pg_ctl'), ['-D', dataDirectory, '-m', 'fast', '-w', '-t', '30', 'stop'], options);
      console.log('Stopped the isolated PostgreSQL server.');
    } catch (error) {
      console.error('Failed to stop test server:', error.message);
      process.exitCode = 1;
    }
  }
  if (runDirectory) console.log(`Test data and logs retained under ${runDirectory}; no system service was installed.`);
}
