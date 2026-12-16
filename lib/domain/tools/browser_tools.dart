import 'dart:async';
import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

import 'tool.dart';

/// ইন-অ্যাপ headless WebView ব্রাউজার সেশন — Browser-Use স্টাইল এজেন্টের
/// ইঞ্জিন। টুলগুলো এটা দিয়ে পেজ খোলে/পড়ে/অ্যাক্ট করে; UI চাইলে একই
/// controller-কে browser_sheet-এ দেখিয়ে "Take Over" করায়।
class BrowserSession {
  BrowserSession._();
  static final BrowserSession instance = BrowserSession._();

  WebViewController? _controller;
  String? _lastError;

  /// টেস্টে ভেতর থেকে controller ঢোকানোর জন্য।
  WebViewController? get debugController => _controller;

  WebViewController _ensureController() {
    final existing = _controller;
    if (existing != null) return existing;
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent('Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/124 Mobile Safari/537.36');
    _controller = c;
    return c;
  }

  /// পেজ খোলা + DOM/network settle (load-stop + ছোট delay)।
  Future<void> open(String url) async {
    final c = _ensureController();
    final loaded = Completer<void>();
    var settled = false;
    c.setNavigationDelegate(NavigationDelegate(
      onPageFinished: (_) {
        if (!settled) {
          settled = true;
          loaded.complete();
        }
      },
      onWebResourceError: (e) => _lastError = e.description,
    ));
    final uri = Uri.tryParse(url);
    final target = (uri == null || !uri.hasScheme)
        ? 'https://$url'
        : url;
    await c.loadRequest(Uri.parse(target));
    // কিছু সাইটে onLoadStop দেরিতে হয় — timeout-সহ অপেক্ষা।
    await loaded.future.timeout(const Duration(seconds: 20),
        onTimeout: () {});
    await Future<void>.delayed(const Duration(milliseconds: 1500));
  }

  /// DOM extractor — টেস্টযোগ্য pure JS (browser_dom_script)।
  static const String domScript = '''
(function(){
  function visible(el){
    var r = el.getBoundingClientRect();
    if (r.width <= 0 || r.height <= 0) return false;
    var st = getComputedStyle(el);
    return st.visibility !== 'hidden' && st.display !== 'none';
  }
  var els = [];
  var nodes = document.querySelectorAll('a,button,input,select,textarea,[role=button],[onclick]');
  for (var i = 0; i < nodes.length && els.length < 60; i++) {
    var el = nodes[i];
    if (!visible(el)) continue;
    var r = el.getBoundingClientRect();
    var label = (el.innerText || el.value || el.placeholder ||
      el.getAttribute('aria-label') || el.getAttribute('title') ||
      el.textContent || '').replace(/\\s+/g,' ').trim().slice(0, 80);
    els.push({
      tag: el.tagName.toLowerCase(),
      label: label,
      x: Math.round(r.x + r.width / 2),
      y: Math.round(r.y + r.height / 2),
      href: el.getAttribute('href') || ''
    });
  }
  window.__shElements = els;
  var body = document.body.cloneNode(true);
  var junk = body.querySelectorAll('script,style,nav,footer,header,aside,noscript');
  for (var j = 0; j < junk.length; j++) junk[j].remove();
  var text = (body.innerText || '').replace(/\\n{3,}/g, '\\n\\n').trim().slice(0, 6000);
  return JSON.stringify({title: document.title, url: location.href, text: text, elements: els});
})()
''';

  /// বর্তমান পেজ inspect — structured BrowserPage।
  Future<BrowserPage> inspect() async {
    final c = _ensureController();
    try {
      final raw = await c.runJavaScriptReturningResult(domScript);
      return BrowserPage.parse(raw.toString());
    } catch (e) {
      return BrowserPage(
        title: '(inspect failed)',
        url: '(unknown)',
        text: _lastError ?? '$e',
        elements: const [],
      );
    }
  }

  Future<void> click(int elementIndex) async {
    final c = _ensureController();
    await c.runJavaScript('''
      (function(){
        var els = window.__shElements || [];
        var el = els[$elementIndex];
        if (!el) return 'no element $elementIndex';
        var real = document.elementFromPoint(el.x, el.y) || el;
        real.click();
        return 'clicked';
      })()
    ''');
    await _settleAfterAction();
  }

  Future<void> type(int elementIndex, String text) async {
    final c = _ensureController();
    final escaped = jsonEncode(text);
    await c.runJavaScript('''
      (function(){
        var els = window.__shElements || [];
        var meta = els[$elementIndex];
        if (!meta) return 'no element $elementIndex';
        var el = document.elementFromPoint(meta.x, meta.y);
        if (!el) return 'element not on screen';
        el.focus();
        var proto = el instanceof HTMLTextAreaElement
            ? HTMLTextAreaElement.prototype
            : HTMLInputElement.prototype;
        var setter = Object.getOwnPropertyDescriptor(proto, 'value').set;
        setter.call(el, $escaped);
        el.dispatchEvent(new Event('input', {bubbles: true}));
        el.dispatchEvent(new Event('change', {bubbles: true}));
        return 'typed';
      })()
    ''');
    await _settleAfterAction();
  }

  Future<void> scroll(String direction) async {
    final c = _ensureController();
    final dy = direction == 'up' ? -600 : 600;
    await c.runJavaScript('window.scrollBy({top: $dy, behavior: "smooth"});');
    await _settleAfterAction();
  }

  Future<void> goBack() async {
    final c = _ensureController();
    if (await c.canGoBack()) {
      await c.goBack();
    }
    await _settleAfterAction();
  }

  Future<void> _settleAfterAction() async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  /// Sheet থেকে UI "Take Over" — ইউজার শেষ করলে আবার inspect করা হয়।
  Future<BrowserPage> inspectAfterTakeOver() => inspect();
}

/// একটা পেজের স্ট্রাকচার্ড স্ন্যাপশট।
class BrowserPage {
  const BrowserPage({
    required this.title,
    required this.url,
    required this.text,
    required this.elements,
  });

  final String title;
  final String url;
  final String text;
  final List<BrowserElement> elements;

  /// extractor-এর JSON আউটপুট পার্স (ইউনিট-টেস্টযোগ্য)।
  static BrowserPage parse(String raw) {
    var body = raw.trim();
    // Android WebView কখনো কখনো JSON-কে উদ্ধৃতি দিয়ে মোড়ে।
    if (body.startsWith('"') && body.endsWith('"')) {
      try {
        body = jsonDecode(body) as String;
      } catch (_) {}
    }
    try {
      final map = jsonDecode(body) as Map<String, dynamic>;
      return BrowserPage(
        title: '${map['title'] ?? ''}',
        url: '${map['url'] ?? ''}',
        text: '${map['text'] ?? ''}',
        elements: ((map['elements'] as List?) ?? const [])
            .map((e) => BrowserElement.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
    } catch (_) {
      return BrowserPage(
        title: '(unparseable)',
        url: '(unknown)',
        text: raw.length > 2000 ? raw.substring(0, 2000) : raw,
        elements: const [],
      );
    }
  }

  /// এজেন্টের জন্য নাম্বার-সহ ইন্টারঅ্যাক্টিভ এলিমেন্ট লিস্ট।
  String renderedElements() {
    if (elements.isEmpty) return '(no interactive elements)';
    final b = StringBuffer();
    for (var i = 0; i < elements.length; i++) {
      final e = elements[i];
      final kind = e.tag == 'input' || e.tag == 'textarea'
          ? '<input>'
          : (e.tag == 'a' ? '<a href>' : '<${e.tag}>');
      b.writeln('[$i] $kind ${e.label.isEmpty ? '(no label)' : e.label}'
          '${e.href.isEmpty ? '' : ' → ${e.href}'}'
          ' @ (${e.x},${e.y})');
    }
    return b.toString();
  }
}

class BrowserElement {
  const BrowserElement({
    required this.tag,
    required this.label,
    required this.x,
    required this.y,
    required this.href,
  });

  final String tag;
  final String label;
  final int x;
  final int y;
  final String href;

  static BrowserElement fromJson(Map<String, dynamic> j) => BrowserElement(
        tag: '${j['tag'] ?? ''}',
        label: '${j['label'] ?? ''}',
        x: (j['x'] as num?)?.toInt() ?? 0,
        y: (j['y'] as num?)?.toInt() ?? 0,
        href: '${j['href'] ?? ''}',
      );
}

/// browser_open / browser_inspect — পড়া ও ইনডেক্সিং (safe)।
class BrowserOpenTool extends AgentTool {
  BrowserOpenTool({this.inspectOnly = false});
  final bool inspectOnly;

  @override
  String get name => inspectOnly ? 'browser_inspect' : 'browser_open';

  @override
  String get description => inspectOnly
      ? 'Re-index the current browser page: returns title, URL, readable text '
          'and the numbered list of interactive elements.'
      : 'Open a URL in the in-app browser (JavaScript rendered), wait for the '
          'page to settle, and return the page title, readable text and a '
          'numbered list of interactive elements ([i] <tag> label @ x,y) that '
          'browser_act can click or type into.';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          if (!inspectOnly)
            'url': {'type': 'string'},
        },
        'required': inspectOnly ? const [] : const ['url'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final session = BrowserSession.instance;
    if (!inspectOnly) {
      final url = (args['url'] ?? '').toString().trim();
      if (url.isEmpty) return 'Error: url is required.';
      await session.open(url);
    }
    final page = await session.inspect();
    return 'Page: ${page.title}\nURL: ${page.url}\n\n'
        '${page.text}\n\nINTERACTIVE ELEMENTS:\n${page.renderedElements()}';
  }
}

/// browser_act — click/type/scroll/go_back (ask — Smart মোডে অনুমোদন লাগে;
/// সাথে "View / Take Over" বাটন দিয়ে ইউজার লাইভ WebView নিতে পারে)।
class BrowserActTool extends AgentTool {
  @override
  String get name => 'browser_act';

  @override
  String get description =>
      'Act on the currently open browser page: click an indexed element, type '
      'text into an input, scroll, or go back. Clicking and typing require '
      'user approval — the user may also take over the live browser manually '
      '(e.g. for login or CAPTCHA), so handle a later browser_inspect result '
      'reflecting their changes.';

  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'action': {
            'type': 'string',
            'enum': ['click', 'type', 'scroll', 'go_back'],
          },
          'element_index': {
            'type': 'integer',
            'description': 'Element index from browser_open/browser_inspect (for click/type).',
          },
          'text': {
            'type': 'string',
            'description': 'Text to type (for type).',
          },
          'direction': {
            'type': 'string',
            'enum': ['down', 'up'],
            'description': 'Scroll direction (for scroll).',
          },
        },
        'required': ['action'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final session = BrowserSession.instance;
    final action = (args['action'] ?? '').toString();
    final index = (args['element_index'] as num?)?.toInt();
    switch (action) {
      case 'click':
        if (index == null) return 'Error: element_index is required for click.';
        await session.click(index);
      case 'type':
        if (index == null) return 'Error: element_index is required for type.';
        final text = (args['text'] ?? '').toString();
        if (text.isEmpty) return 'Error: text is required for type.';
        await session.type(index, text);
      case 'scroll':
        await session.scroll((args['direction'] ?? 'down').toString());
      case 'go_back':
        await session.goBack();
      default:
        return 'Error: unknown action "$action".';
    }
    final page = await session.inspect();
    return 'Action "$action" done. New page state:\n'
        'Page: ${page.title}\nURL: ${page.url}\n\n'
        '${page.text.length > 2000 ? page.text.substring(0, 2000) : page.text}\n\n'
        'INTERACTIVE ELEMENTS:\n${page.renderedElements()}';
  }
}

