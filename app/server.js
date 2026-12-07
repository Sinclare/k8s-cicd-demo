'use strict';

const http = require('http');
const os = require('os');

const PORT = process.env.PORT || 8080;
const APP_VERSION = process.env.APP_VERSION || 'dev';
const APP_COLOR = process.env.APP_COLOR || 'blue';

const server = http.createServer((req, res) => {
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('X-App-Version', APP_VERSION);

  if (req.url === '/healthz') {
    res.writeHead(200);
    res.end(JSON.stringify({ status: 'ok', version: APP_VERSION }));
    return;
  }

  if (req.url === '/readyz') {
    res.writeHead(200);
    res.end(JSON.stringify({ status: 'ready' }));
    return;
  }

  res.writeHead(200);
  res.end(JSON.stringify({
    message: 'Hello from Kubernetes',
    version: APP_VERSION,
    color: APP_COLOR,
    hostname: os.hostname(),
    pod_ip: process.env.POD_IP || 'unknown',
    node_name: process.env.NODE_NAME || 'unknown',
    timestamp: new Date().toISOString()
  }, null, 2));
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`server listening on 0.0.0.0:${PORT}, version=${APP_VERSION}`);
});
