"use strict";

const CACHE_NAME = "cosmeticos-hg-web-2.20.42-136";
const APP_SHELL = [
  "/",
  "/index.html",
  "/flutter_bootstrap.js",
  "/flutter.js",
  "/main.dart.js",
  "/canvaskit/canvaskit.js",
  "/canvaskit/canvaskit.wasm",
  "/canvaskit/chromium/canvaskit.js",
  "/canvaskit/chromium/canvaskit.wasm",
  "/manifest.json",
  "/version.json",
  "/assets/env",
  "/assets/AssetManifest.bin",
  "/assets/AssetManifest.bin.json",
  "/assets/FontManifest.json",
  "/assets/fonts/MaterialIcons-Regular.otf",
  "/favicon.png",
];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(APP_SHELL))
  );
  self.skipWaiting();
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
    caches.match(request).then((cached) =>
      cached ||
      fetch(request).then((response) => {
        if (response.ok) {
          const copy = response.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
        }
        return response;
      })
    ).catch(() => {
      if (request.mode === "navigate") return caches.match("/index.html");
      return Response.error();
    })
  );
});
