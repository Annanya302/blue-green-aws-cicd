'use strict';

const express = require('express');
const os = require('os');

// ---------- Configuration (from environment variables) ----------
const PORT = process.env.PORT || 3000;
const APP_COLOR = (process.env.APP_COLOR || 'blue').toLowerCase();
const APP_VERSION = process.env.APP_VERSION || '1.0.0';
const FAIL_HEALTH = process.env.FAIL_HEALTH === 'true';

// Only these background colours are allowed, so an unexpected value
// can never be injected into the HTML page.
const COLORS = {
  blue: '#1e66d0',
  green: '#1f9d55',
};
const backgroundColor = COLORS[APP_COLOR] || '#555555';

const startedAt = new Date().toISOString();
const app = express();

// ---------- Request logging (goes to stdout, later to CloudWatch) ----------
app.use((req, res, next) => {
  console.log(
    JSON.stringify({
      time: new Date().toISOString(),
      method: req.method,
      path: req.url,
      color: APP_COLOR,
      version: APP_VERSION,
    })
  );
  next();
});

// ---------- Routes ----------

// Health check: the ALB calls this. 200 = healthy, 500 = unhealthy.
app.get('/health', (req, res) => {
  if (FAIL_HEALTH) {
    return res.status(500).json({ status: 'unhealthy', color: APP_COLOR, version: APP_VERSION });
  }
  res.status(200).json({ status: 'healthy', color: APP_COLOR, version: APP_VERSION });
});

// Machine-readable info: the pipeline will use this to confirm WHICH version is live.
app.get('/api/info', (req, res) => {
  res.json({
    color: APP_COLOR,
    version: APP_VERSION,
    hostname: os.hostname(),
    startedAt,
  });
});

// Home page: a coloured page so you can SEE the switch during your demo.
app.get('/', (req, res) => {
  res.send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${APP_COLOR.toUpperCase()} environment</title>
  <style>
    body { margin: 0; min-height: 100vh; display: flex; align-items: center;
           justify-content: center; font-family: Arial, sans-serif;
           background: ${backgroundColor}; color: #fff; text-align: center; }
    .card { background: rgba(0,0,0,0.25); padding: 2rem 3rem; border-radius: 12px; }
    h1 { margin-top: 0; font-size: 3rem; }
  </style>
</head>
<body>
  <div class="card">
    <h1>${APP_COLOR.toUpperCase()} Environment</h1>
    <p>Version: <strong>${APP_VERSION}</strong></p>
    <p>Served by: ${os.hostname()}</p>
  </div>
</body>
</html>`);
});

// ---------- Start the server and handle shutdown ----------
const server = app.listen(PORT, () => {
  console.log(`App started on port ${PORT} | color=${APP_COLOR} version=${APP_VERSION} failHealth=${FAIL_HEALTH}`);
});

function shutdown(signal) {
  console.log(`${signal} received, shutting down gracefully...`);
  server.close(() => {
    console.log('All connections closed. Bye.');
    process.exit(0);
  });
  // Safety net: force exit if connections do not close in 10 seconds.
  setTimeout(() => process.exit(1), 10000).unref();
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));