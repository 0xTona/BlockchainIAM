import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import fs from "node:fs";
import path from "node:path";

const DEMO_ROOT = path.resolve(__dirname, "..");

function daoArtifactsPlugin() {
  return {
    name: "dao-artifacts-api",
    configureServer(server) {
      server.middlewares.use("/api/deployments", (_req, res) => {
        try {
          const data = fs.readFileSync(path.join(DEMO_ROOT, "deployments.json"), "utf8");
          res.setHeader("Content-Type", "application/json");
          res.end(data);
        } catch (err) {
          res.statusCode = 404;
          res.end(JSON.stringify({ error: "deployments.json not found" }));
        }
      });
    },
  };
}

export default defineConfig({
  plugins: [react(), tailwindcss(), daoArtifactsPlugin()],
  server: {
    fs: {
      allow: [DEMO_ROOT],
    },
  },
});
