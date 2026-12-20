/* Notificaciones locales: no registra suscripciones push ni escribe en la API. */
(() => {
  const desktop = new Map();
  const versions = new Map();
  const base = () => new URL(document.baseURI);
  const scope = () => new URL('task-notification-events/', base()).href;
  let registration;

  const permission = () => {
    if (!globalThis.isSecureContext || !('Notification' in globalThis)) {
      return 'unsupported';
    }
    return Notification.permission;
  };

  async function worker() {
    if (!navigator.serviceWorker) return null;
    if (!registration) {
      registration = navigator.serviceWorker.register(
        new URL('task_notifications_worker.js', base()).href,
        // Un ámbito separado evita sustituir el service worker de Flutter.
        { scope: scope() },
      ).then(async (reg) => {
        if (reg.active) return reg;
        const installing = reg.installing || reg.waiting;
        if (!installing) throw new Error('No hay worker de avisos');
        await new Promise((resolve, reject) => {
          const timer = setTimeout(() => finish(new Error('Worker no disponible')), 6000);
          const changed = () => {
            if (installing.state === 'activated') finish();
            if (installing.state === 'redundant') finish(new Error('Worker retirado'));
          };
          const finish = (error) => {
            clearTimeout(timer);
            installing.removeEventListener('statechange', changed);
            error ? reject(error) : resolve();
          };
          installing.addEventListener('statechange', changed);
          changed();
        });
        return reg;
      }).catch(() => {
        registration = null;
        return null;
      });
    }
    return registration;
  }

  async function clear(owner) {
    versions.set(owner, (versions.get(owner) || 0) + 1);
    for (const [tag, item] of desktop) {
      if (item.owner === owner) {
        item.notification.close();
        desktop.delete(tag);
      }
    }
    try {
      const reg = await navigator.serviceWorker?.getRegistration(scope());
      const notices = await reg?.getNotifications();
      for (const notice of notices || []) {
        if (notice.data?.owner === owner) notice.close();
      }
    } catch (_) { /* El cierre de sesión sigue disponible. */ }
  }

  globalThis.autovidaTaskNotifications = {
    permission,
    async requestPermission() {
      if (permission() !== 'default') return permission();
      try {
        return await Notification.requestPermission();
      } catch (_) {
        return 'unsupported';
      }
    },
    async show(owner, key, title, body) {
      if (permission() !== 'granted') return false;
      const version = versions.get(owner) || 0;
      const tag = `autovida-task/${owner}/${key}`;
      const options = {
        body, tag, lang: 'es',
        icon: new URL('icons/Icon-192.png', base()).href,
        data: { owner, url: base().href },
      };
      const active = () => version === (versions.get(owner) || 0);
      try {
        const reg = await worker();
        if (!active()) return false;
        if (reg) {
          await reg.showNotification(title, options);
          if (!active()) {
            for (const notice of await reg.getNotifications({ tag })) notice.close();
            return false;
          }
        } else {
          // En escritorio puede funcionar sin SW; en móvil el error activa el popup.
          const notification = new Notification(title, options);
          desktop.set(tag, { owner, notification });
          notification.onclick = () => { globalThis.focus(); notification.close(); };
          notification.onclose = () => desktop.delete(tag);
        }
        return true;
      } catch (_) {
        return false;
      }
    },
    clear,
  };
})();
