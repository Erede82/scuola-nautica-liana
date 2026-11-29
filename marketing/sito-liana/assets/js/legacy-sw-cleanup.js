(() => {
  const TARGET_PATH = "/flutter_service_worker.js";

  const isLegacyFlutterWorker = (registration) => {
    const workers = [
      registration.active,
      registration.waiting,
      registration.installing,
    ];
    return workers.some((worker) => {
      if (!worker || !worker.scriptURL) return false;
      try {
        return new URL(worker.scriptURL).pathname === TARGET_PATH;
      } catch {
        return false;
      }
    });
  };

  const cleanup = () => {
    if (!("serviceWorker" in navigator)) return;

    navigator.serviceWorker
      .getRegistrations()
      .then((registrations) => {
        registrations.forEach((registration) => {
          try {
            if (!isLegacyFlutterWorker(registration)) return;
            registration.unregister().catch(() => {});
          } catch {
            /* best-effort */
          }
        });
      })
      .catch(() => {});
  };

  const schedule = () => {
    if (typeof window.requestIdleCallback === "function") {
      window.requestIdleCallback(() => cleanup(), { timeout: 3000 });
      return;
    }
    window.setTimeout(cleanup, 0);
  };

  if (document.readyState === "complete") {
    schedule();
  } else {
    window.addEventListener("load", schedule, { once: true });
  }
})();
