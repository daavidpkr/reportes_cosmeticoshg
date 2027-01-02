"use strict";

const CACHE_NAME = "cosmeticos-hg-web-2.20.43-137";
const MAIN_BUNDLE = "__MAIN_BUNDLE__";
const BOOTSTRAP_BUNDLE = "__BOOTSTRAP_BUNDLE__";
const SCOPE_URL = new URL("./", self.registration.scope || self.location.href);

const resolveBundle = (value, fallback) =>
  value.startsWith("__") ? fallback : value;

const APP_SHELL = [
  "./",
  "./index.html",
  `./${resolveBundle(BOOTSTRAP_BUNDLE, "flutter_bootstrap.js")}`,
  "./flutter.js",
  `./${resolveBundle(MAIN_BUNDLE, "main.dart.js")}`,
  "./canvaskit/canvaskit.js",
  "./canvaskit/canvaskit.wasm",
  "./canvaskit/chromium/canvaskit.js",
  "./canvaskit/chromium/canvaskit.wasm",
  "./manifest.json",
  "./version.json",
  "./assets/env",
  "./assets/AssetManifest.bin",
  "./assets/AssetManifest.bin.json",
  "./assets/FontManifest.json",
  "./assets/fonts/MaterialIcons-Regular.otf",
  "./favicon.png",
].map((path) => new URL(path, SCOPE_URL).toString());

async function precacheShell() {
  const cache = await caches.open(CACHE_NAME);
  await Promise.all(
    APP_SHELL.map(async (url) => {
      try {
        const response = await fetch(url, { cache: "no-store" });
        if (response.ok) await cache.put(url, response);
      } catch (_) {
        // Optional resources must not prevent the worker from installing.
      }
    })
  );
}

self.addEventListener("install", (event) => {
  event.waitUntil(precacheShell().then(() => self.skipWaiting()));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key.startsWith("cosmeticos-hg-web-") && key !== CACHE_NAME)
            .map((key) => caches.delete(key))
        )
      )
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET") return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  event.respondWith(
    caches.match(request, { ignoreSearch: true }).then((cached) =>
      cached ||
      fetch(request).then((response) => {
        if (response.ok) {
          const copy = response.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
        }
        return response;
      })
    ).catch(() => {
      if (request.mode === "navigate") {
        return caches.match(new URL("./index.html", SCOPE_URL));
      }
      return Response.error();
    })
  );
});
