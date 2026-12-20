const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../web/task_notifications.js'), 'utf8');
function browser({ permission = 'granted', secure = true, serviceWorker = true, mobile = false, registrationError = false } = {}) {
  const shown = [], native = [], registrations = [], closed = [];
  let requests = 0;
  class Notification {
    static permission = permission;
    static async requestPermission() { requests++; return this.permission = 'granted'; }
    constructor(title, options) {
      if (mobile) throw new TypeError('Usar service worker');
      native.push({title, options}); this.close = () => closed.push(options.tag);
    }
  }
  const reg = {
    active: {},
    async showNotification(title, options) { shown.push({title, options}); },
    async getNotifications({ tag } = {}) {
      return shown.filter(n => !tag || n.options.tag === tag).map(n => ({
        data: n.options.data, close: () => closed.push(n.options.tag),
      }));
    },
  };
  const context = {
    URL, setTimeout, clearTimeout, Notification, isSecureContext: secure,
    document: {baseURI: 'https://app.example/autovida/'}, focus() {},
    navigator: serviceWorker ? {serviceWorker: {
      async register(url, options) {
        registrations.push({url, options});
        if (registrationError) throw Error('SW bloqueado');
        return reg;
      },
      async getRegistration() { return reg; },
    }} : {},
  };
  vm.runInNewContext(source, context);
  return {api: context.autovidaTaskNotifications, context, reg, shown, native, registrations, closed, requests: () => requests};
}

test('origen no seguro: no solicita permiso ni intenta avisos del sistema', async () => {
  const b = browser({secure:false});
  assert.equal(b.api.permission(), 'unsupported');
  assert.equal(await b.api.show('a','1','Tarea','Cocinar'), false);
  assert.equal(await b.api.requestPermission(), 'unsupported');
  assert.equal(b.requests(), 0);
});
test('el permiso solo se solicita mediante la acción explícita', async () => {
  const b = browser({permission:'default'});
  assert.equal(await b.api.show('a','1','Tarea','Cocinar'), false);
  assert.equal(b.requests(), 0);
  assert.equal(await b.api.requestPermission(), 'granted');
  assert.equal(b.requests(), 1);
});
test('permiso denegado: permite fallback sin repetir la petición', async () => {
  const b = browser({permission:'denied'});
  assert.equal(await b.api.requestPermission(), 'denied');
  assert.equal(await b.api.show('a','1','Tarea','Cocinar'), false);
  assert.equal(b.requests(),0);
});
test('notificación móvil mediante worker con ámbito aislado y nombre de tarea', async () => {
  const b = browser({mobile:true});
  assert.equal(await b.api.show('alumno','2026-12-20/4','AUTOVIDA','Preparar la mochila. Hora: 10:00.'),true);
  assert.equal(b.native.length,0); assert.equal(b.shown.length,1);
  assert.equal(b.shown[0].options.body,'Preparar la mochila. Hora: 10:00.');
  assert.equal(b.registrations[0].url,'https://app.example/autovida/task_notifications_worker.js');
  assert.equal(b.registrations[0].options.scope,'https://app.example/autovida/task-notification-events/');
});
test('escritorio sin service worker usa la API nativa', async () => {
  const b = browser({serviceWorker:false});
  assert.equal(await b.api.show('a','1','AUTOVIDA','Tarea'),true);
  assert.equal(b.native.length,1);
});
test('móvil sin worker: devuelve fallo para presentar popup', async () => {
  const b = browser({mobile:true, registrationError:true});
  assert.equal(await b.api.show('a','1','AUTOVIDA','Tarea'),false);
});
test('limpiar al salir solo cierra los avisos de esa sesión', async () => {
  const b = browser();
  await b.api.show('a','1','AUTOVIDA','Tarea A'); await b.api.show('b','2','AUTOVIDA','Tarea B');
  await b.api.clear('a');
  assert.deepEqual(b.closed,['autovida-task/a/1']);
});
test('salir mientras se prepara un aviso impide mostrarlo', async () => {
  const b = browser(); let release;
  b.context.navigator.serviceWorker.register = () => new Promise(resolve => { release = resolve; });
  const pending = b.api.show('a','1','AUTOVIDA','Tarea');
  await b.api.clear('a'); release(b.reg);
  assert.equal(await pending,false); assert.equal(b.shown.length,0);
});
test('rechazo al pedir permiso no interrumpe la aplicación', async () => {
  const b = browser({permission:'default'});
  b.context.Notification.requestPermission = async () => { throw Error('Bloqueado'); };
  assert.equal(await b.api.requestPermission(),'unsupported');
});
test('pulsar la notificación enfoca la app existente', async () => {
  let handler, waited, focused = false, closed = false, opened = false;
  const self = {registration:{scope:'https://app.example/task-notification-events/'},location:{origin:'https://app.example'},
    addEventListener(name, callback) { if(name === 'notificationclick') handler=callback; },
    clients: {async matchAll() { return [{url:'https://app.example/', async focus() { focused=true; }}]; },async openWindow() { opened=true; }}
  };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname,'../web/task_notifications_worker.js'),'utf8'), {self,URL});
  handler({notification:{data:{url:'https://app.example/'},close() {closed=true;}},waitUntil(p) {waited=p;}});
  await waited; assert.ok(focused); assert.ok(closed); assert.equal(opened,false);
});
