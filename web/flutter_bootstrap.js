{{flutter_js}}
{{flutter_build_config}}

// Flutter 3.44's generated worker only unregisters itself. The app uses a
// versioned worker that actually caches the same-origin application shell.
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
    serviceWorkerUrl: 'offline_service_worker.js',
  },
});
