// Dummy server started when no project is mounted at /app.
// Built on node:http rather than Bun.serve() so the same file runs under
// INTERPRETER=node and INTERPRETER=bun.
const http = require("node:http");

const port = Number(process.env.PORT) || 3001;

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end("Hello World");
});

server.listen(port, () => {
  console.log(`Dummy Server running at http://localhost:${port}`);
});