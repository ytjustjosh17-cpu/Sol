// The headers the live web game is sent with, for the web tests' own servers:
// the ones in server/vercel.json and the host's own cache rule. A test server
// that left them out hid a broken offline copy (1.12.8: Referrer-Policy).
const fs = require('fs'), path = require('path');
const HEADERS = { 'Cache-Control': 'public, max-age=0, must-revalidate' };
for (const rule of JSON.parse(fs.readFileSync(path.join(__dirname, '../server/vercel.json'), 'utf8')).headers) {
  if (rule.source !== '/(.*)') throw new Error(`web_headers.js knows only the rule for every file, not ${rule.source}`);
  for (const h of rule.headers) HEADERS[h.key] = h.value;
}
module.exports = HEADERS;
