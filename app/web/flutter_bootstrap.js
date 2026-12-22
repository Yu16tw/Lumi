{{flutter_js}}
{{flutter_build_config}}

// No service worker settings on purpose. Flutter's own flutter_service_worker.js would
// take the place of sw.js at every start and reload the page once more.
_flutter.loader.load();
