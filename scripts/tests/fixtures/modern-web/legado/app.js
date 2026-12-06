// Padrões legados típicos
var deferred = {};
deferred.promise = new Promise(function (resolve, reject) {
  deferred.resolve = resolve;
  deferred.reject = reject;
});

var controller = new AbortController();
setTimeout(function () { controller.abort(); }, 5000);
fetch('/api/dados', { signal: controller.signal });

var lista = document.getElementById('lista');
lista.innerHTML = '';
lista.appendChild(document.createElement('li'));

var ev = document.createEvent('CustomEvent');
ev.initCustomEvent('pronto', true, true, null);
document.dispatchEvent(ev);

var grupos = {};
[1, 2, 3].forEach(function (n) {
  var k = n % 2 ? 'impar' : 'par';
  (grupos[k] = grupos[k] || []).push(n);
});
