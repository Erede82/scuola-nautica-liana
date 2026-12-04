import 'dart:js_interop';

import 'pwa_runtime_diagnostics.dart';

/// Installa listener osservazionali all'avvio (idempotente).
void installPwaRuntimeDiagnosticsProbe() => _ensureDiagHelpers();

Future<PwaWebDiagnosticsBits> collectPwaWebDiagnostics() async {
  _ensureDiagHelpers();
  await Future<void>.delayed(const Duration(milliseconds: 120));

  final ua = _window.navigator.userAgent;
  final isIOS = RegExp(r'iPad|iPhone|iPod').hasMatch(ua) ||
      (_window.navigator.platform == 'MacIntel' &&
          _window.navigator.maxTouchPoints > 1);
  final displayMode =
      _window.matchMedia('(display-mode: standalone)').matches;
  final navStandalone = _window.navigator.standalone == true;

  var splashFlag = false;
  try {
    splashFlag =
        _window.sessionStorage.getItem('liana_splash_dismissed') == '1';
  } catch (_) {}

  final splashEl = _document.getElementById('liana-splash');
  final dismissedClass =
      _document.documentElement?.classList.contains('liana-splash-dismissed') ==
          true;

  final cacheNamesRaw = _diagCacheNames ?? '';
  final cacheNames = cacheNamesRaw.isEmpty
      ? const <String>[]
      : cacheNamesRaw.split('|').where((e) => e.isNotEmpty).toList();

  final uaBrief = ua.length <= 96 ? ua : '${ua.substring(0, 93)}...';

  return PwaWebDiagnosticsBits(
    isStandalone: displayMode || navStandalone,
    isIosWeb: isIOS,
    displayModeStandalone: displayMode,
    navigatorStandalone: navStandalone,
    splashDismissedFlag: splashFlag,
    splashDomPresent: splashEl != null,
    splashDismissedClass: dismissedClass,
    serviceWorkerControlled: _diagSwControlled == true,
    serviceWorkerRegistrations: _diagSwRegistrations ?? 0,
    cacheStorageAvailable: _diagCacheApi == true,
    cacheNames: cacheNames,
    historyLength: _diagHistoryLength ?? 0,
    navigationType: _diagNavigationType ?? 'unknown',
    bootstrapCount: _diagBootstrapCount ?? 0,
    lastPageshowPersisted: _diagPageshowPersisted ?? 'unknown',
    lastNavEvents: _diagLastNavEvents ?? '',
    userAgentBrief: uaBrief,
  );
}

/// Helper JS: SW/cache + ring eventi nav con TTL 2h.
/// Nessun URL/hash completo (niente token in fragment), solo tipi evento.
void _ensureDiagHelpers() {
  try {
    _eval(r'''
(function(){
  var TTL_MS=2*60*60*1000;
  var META_KEY='liana_diag_meta_ts';
  function now(){ return Date.now(); }
  function touchMeta(){
    try { sessionStorage.setItem(META_KEY, String(now())); } catch(_) {}
  }
  function expired(){
    try {
      var raw=sessionStorage.getItem(META_KEY);
      if(!raw) return false;
      var ts=parseInt(raw,10);
      if(!isFinite(ts)) return true;
      return (now()-ts)>TTL_MS;
    } catch(_) { return false; }
  }
  function clearDiag(){
    try {
      sessionStorage.removeItem('liana_diag_bootstrap_count');
      sessionStorage.removeItem('liana_diag_nav_events');
      sessionStorage.removeItem('liana_diag_pageshow_persisted');
      sessionStorage.removeItem(META_KEY);
    } catch(_) {}
  }
  if(expired()) clearDiag();
  function bumpBootstrap(){
    try {
      var k='liana_diag_bootstrap_count';
      var n=parseInt(sessionStorage.getItem(k)||'0',10);
      if(!isFinite(n)||n<0) n=0;
      n+=1;
      sessionStorage.setItem(k, String(n));
      window.lianaDiagBootstrapCount=n;
      touchMeta();
    } catch(_) { window.lianaDiagBootstrapCount=0; }
  }
  function pushEvt(label){
    try {
      var k='liana_diag_nav_events';
      var cur=sessionStorage.getItem(k)||'';
      var next=cur ? (cur+';'+label) : label;
      var parts=next.split(';');
      if(parts.length>12) parts=parts.slice(parts.length-12);
      next=parts.join(';');
      sessionStorage.setItem(k, next);
      window.lianaDiagLastNavEvents=next;
      touchMeta();
    } catch(_) {}
  }
  function readNavType(){
    try {
      var list=performance.getEntriesByType && performance.getEntriesByType('navigation');
      if(list && list.length && list[0].type) return String(list[0].type);
    } catch(_) {}
    return 'unknown';
  }
  window.lianaDiagSwControlled=false;
  window.lianaDiagSwRegistrations=0;
  window.lianaDiagCacheApi=false;
  window.lianaDiagCacheNames='';
  window.lianaDiagHistoryLength=0;
  window.lianaDiagNavigationType=readNavType();
  window.lianaDiagBootstrapCount=0;
  window.lianaDiagLastNavEvents='';
  window.lianaDiagPageshowPersisted='unknown';
  try { window.lianaDiagHistoryLength=history.length||0; } catch(_) {}
  try {
    window.lianaDiagBootstrapCount=parseInt(sessionStorage.getItem('liana_diag_bootstrap_count')||'0',10)||0;
    window.lianaDiagLastNavEvents=sessionStorage.getItem('liana_diag_nav_events')||'';
    window.lianaDiagPageshowPersisted=sessionStorage.getItem('liana_diag_pageshow_persisted')||'unknown';
  } catch(_) {}
  if(!window.__lianaDiagNavListenersInstalled){
    window.__lianaDiagNavListenersInstalled=true;
    bumpBootstrap();
    pushEvt('boot:'+window.lianaDiagNavigationType);
    window.addEventListener('pageshow', function(ev){
      var p=!!(ev && ev.persisted);
      try {
        sessionStorage.setItem('liana_diag_pageshow_persisted', p?'true':'false');
        window.lianaDiagPageshowPersisted=p?'true':'false';
      } catch(_) {}
      pushEvt('pageshow:p'+(p?'1':'0'));
      try { window.lianaDiagHistoryLength=history.length||0; } catch(_) {}
    });
    window.addEventListener('pagehide', function(ev){
      pushEvt('pagehide:p'+((ev && ev.persisted)?'1':'0'));
    });
    window.addEventListener('popstate', function(){
      pushEvt('popstate');
      try { window.lianaDiagHistoryLength=history.length||0; } catch(_) {}
    });
    window.addEventListener('hashchange', function(){
      // Mai loggare location.hash (può contenere token Auth).
      pushEvt('hashchange');
    });
  }
  try {
    window.lianaDiagSwControlled=!!(navigator.serviceWorker && navigator.serviceWorker.controller);
  } catch(_) {}
  try {
    if(navigator.serviceWorker && navigator.serviceWorker.getRegistrations){
      navigator.serviceWorker.getRegistrations().then(function(regs){
        window.lianaDiagSwRegistrations=regs?regs.length:0;
      }).catch(function(){});
    }
  } catch(_) {}
  try {
    if(window.caches && caches.keys){
      window.lianaDiagCacheApi=true;
      caches.keys().then(function(keys){
        window.lianaDiagCacheNames=(keys||[]).join('|');
      }).catch(function(){});
    }
  } catch(_) {}
})();
''');
  } catch (_) {}
}

@JS('eval')
external void _eval(String code);

@JS('lianaDiagSwControlled')
external bool? get _diagSwControlled;

@JS('lianaDiagSwRegistrations')
external int? get _diagSwRegistrations;

@JS('lianaDiagCacheApi')
external bool? get _diagCacheApi;

@JS('lianaDiagCacheNames')
external String? get _diagCacheNames;

@JS('lianaDiagHistoryLength')
external int? get _diagHistoryLength;

@JS('lianaDiagNavigationType')
external String? get _diagNavigationType;

@JS('lianaDiagBootstrapCount')
external int? get _diagBootstrapCount;

@JS('lianaDiagPageshowPersisted')
external String? get _diagPageshowPersisted;

@JS('lianaDiagLastNavEvents')
external String? get _diagLastNavEvents;

@JS('document')
external _Doc get _document;

@JS('window')
external _Win get _window;

extension type _Doc(JSObject _) implements JSObject {
  external _HtmlEl? getElementById(String id);
  external _HtmlEl? get documentElement;
}

extension type _HtmlEl(JSObject _) implements JSObject {
  external _DomTokenList get classList;
}

extension type _DomTokenList(JSObject _) implements JSObject {
  external bool contains(String token);
}

extension type _Win(JSObject _) implements JSObject {
  external _Nav get navigator;
  external _Storage get sessionStorage;
  external _MediaQueryList matchMedia(String query);
}

extension type _Nav(JSObject _) implements JSObject {
  external String get userAgent;
  external String get platform;
  external int get maxTouchPoints;
  external bool? get standalone;
}

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
}

extension type _MediaQueryList(JSObject _) implements JSObject {
  external bool get matches;
}
