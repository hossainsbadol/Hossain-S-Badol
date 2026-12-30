import express from 'express';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
app.disable('x-powered-by');

const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';

// Security headers (kept iframe-friendly for preview; no X-Frame-Options)
app.use((_req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin-allow-popups');
  next();
});

const assetsDir = path.join(__dirname, 'public', 'assets', 'aistudio');
const uploadedLogoPath = path.join(assetsDir, 'logo_fd6e87de.jpg');
const logoPngPath = path.join(__dirname, 'logo.png');
const logoJpgPath = path.join(__dirname, 'logo.jpg');
const configPath = path.join(__dirname, 'config.js');
const indexPath = path.join(__dirname, 'index.html');

// Block direct requests to internal/source/config files and dotfiles
const blockedExact = new Set([
  '/server.js',
  '/schema.sql',
  '/package.json',
  '/package-lock.json',
  '/bun.lock',
  '/bun.lockb',
  '/vercel.json',
  '/metadata.json',
  '/README.md',
  '/.env',
  '/.env.example'
]);

app.use((req, res, next) => {
  const reqPath = (req.path || '/').toLowerCase();
  if (
    blockedExact.has(reqPath) ||
    reqPath.split('/').some(seg => seg.startsWith('.') && seg.length > 1) ||
    reqPath.endsWith('.sql') ||
    reqPath.endsWith('.env')
  ) {
    return res.status(404).type('text/plain').send('Not Found');
  }
  next();
});

// Serve uploaded static assets safely with dotfiles denied
app.use('/assets/aistudio', express.static(assetsDir, {
  dotfiles: 'deny',
  index: false,
  fallthrough: true,
  maxAge: '7d'
}));

// Serve only public client config
app.get('/config.js', (_req, res) => {
  res.setHeader('Cache-Control', 'no-cache, must-revalidate');
  res.sendFile(configPath);
});

const sendActiveLogo = (_req, res) => {
  if (fs.existsSync(uploadedLogoPath)) {
    return res.sendFile(uploadedLogoPath);
  }
  if (fs.existsSync(logoPngPath)) {
    return res.sendFile(logoPngPath);
  }
  if (fs.existsSync(logoJpgPath)) {
    return res.sendFile(logoJpgPath);
  }
  return res.status(404).end();
};

app.get('/logo.jpg', sendActiveLogo);
app.get('/logo.png', sendActiveLogo);

app.get('/', (_req, res) => {
  res.setHeader('Cache-Control', 'no-cache, must-revalidate');
  res.sendFile(indexPath);
});

// Return 404 for missing static asset requests instead of HTML fallback
app.use('/assets', (_req, res) => {
  res.status(404).end();
});

// SPA / clean-URL fallback matching vercel.json cleanUrls
app.use((req, res) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return res.status(405).type('text/plain').send('Method Not Allowed');
  }
  res.setHeader('Cache-Control', 'no-cache, must-revalidate');
  res.sendFile(indexPath);
});

// Safe global error handler (never expose internal stack traces)
app.use((_err, _req, res, _next) => {
  res.status(500).type('text/plain').send('Internal Server Error');
});

app.listen(PORT, HOST, () => {
  console.log(`Server running at http://${HOST}:${PORT}`);
});
