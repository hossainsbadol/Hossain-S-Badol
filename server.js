import express from 'express';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';

// Match security headers from vercel.json
app.use((_req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  next();
});

const assetsDir = path.join(__dirname, 'public', 'assets', 'aistudio');
const uploadedLogoPath = path.join(assetsDir, 'logo_fd6e87de.jpg');
const logoPngPath = path.join(__dirname, 'logo.png');
const logoJpgPath = path.join(__dirname, 'logo.jpg');
const configPath = path.join(__dirname, 'config.js');
const indexPath = path.join(__dirname, 'index.html');

// Serve uploaded static assets safely
app.use('/assets/aistudio', express.static(assetsDir));

// Serve only public client assets (avoid exposing schema.sql, server.js, etc.)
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

// SPA / clean-URL fallback matching vercel.json cleanUrls
app.use((_req, res) => {
  res.setHeader('Cache-Control', 'no-cache, must-revalidate');
  res.sendFile(indexPath);
});

app.listen(PORT, HOST, () => {
  console.log(`Server running at http://${HOST}:${PORT}`);
});
