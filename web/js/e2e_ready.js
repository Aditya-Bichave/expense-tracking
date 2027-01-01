// Lets the smoke and E2E tests wait until the app has started.
window.E2E_FLUTTER_READY = false;
window.setFlutterReady = function() {
  window.E2E_FLUTTER_READY = true;
};
