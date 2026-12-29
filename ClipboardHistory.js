// Clipboard History — iOS 28-style tweak for lara f2
// Persists history across resprings via NSUserDefaults on disk.
// Floating clipboard button on screen; tap to open history panel.
//
// @param: switch | enabled | Enable Clipboard History | true
// @param: slider | maxItems | Max History Items | 50 | 10-200
// @param: color | tintColor | Accent Color | #007AFF

(() => {
  if (!r_pref_bool("enabled")) {
    log("Clipboard History is disabled");
    return;
  }

  var MAX_ITEMS = parseInt(r_pref_num("maxItems")) || 50;
  var TINT_HEX  = r_pref_str("tintColor") || "#007AFF";
  var TAG_BUTTON  = 0xCB0A01;
  var TAG_OVERLAY = 0xCB0A02;

  var clipHistory = [];
  var lastClip = "";
  var panelVisible = false;
  var tintColor = null;
  var buttonInjected = false;

  // ────────────────────── Helpers ──────────────────────

  function allocStr(s) { return r_nsstr(s); }
  function relStr(ptr) { r_msg2(ptr, "release"); }

  function makeRect(x, y, w, h) {
    var s = allocStr("{{" + x + "," + y + "},{" + w + "," + h + "}}");
    var rect = r_msg2(r_class("NSCoder"), "CGRectFromString:", s);
    relStr(s);
    return rect;
  }

  function makeSize(w, h) {
    var s = allocStr("{" + w + "," + h + "}");
    var size = r_msg2(r_class("NSCoder"), "CGSizeFromString:", s);
    relStr(s);
    return size;
  }

  function makePoint(x, y) {
    var s = allocStr("{" + x + "," + y + "}");
    var pt = r_msg2(r_class("NSCoder"), "CGPointFromString:", s);
    relStr(s);
    return pt;
  }

  function setFrame(view, x, y, w, h) {
    r_msg2_main(view, "setFrame:", makeRect(x, y, w, h));
  }

  function initTintColor() {
    var hex = TINT_HEX.replace("#", "");
    var r = parseInt(hex.substring(0, 2), 16) / 255;
    var g = parseInt(hex.substring(2, 4), 16) / 255;
    var b = parseInt(hex.substring(4, 6), 16) / 255;
    var str = allocStr(r + " " + g + " " + b + " 1.0");
    var ci = r_msg2(r_class("CIColor"), "colorWithString:", str);
    tintColor = r_msg2(r_class("UIColor"), "colorWithCIColor:", ci);
    relStr(str);
  }

  function sysColor(name) {
    return r_msg2(r_class("UIColor"), name + "Color");
  }

  function sysFont(size, weight) {
    return r_msg2(r_class("UIFont"), "systemFontOfSize:weight:", size, weight);
  }

  function sfImage(name, ptSize) {
    var cfg = r_msg2(
      r_class("UIImageSymbolConfiguration"),
      "configurationWithPointSize:weight:",
      ptSize || 20, 0.4
    );
    var ns = allocStr(name);
    var img = r_msg2(r_class("UIImage"), "systemImageNamed:withConfiguration:", ns, cfg);
    relStr(ns);
    return img;
  }

  function timeAgo(ts) {
    var d = (Date.now() - ts) / 1000;
    if (d < 60)    return "Just now";
    if (d < 3600)  return Math.floor(d / 60) + "m ago";
    if (d < 86400) return Math.floor(d / 3600) + "h ago";
    return Math.floor(d / 86400) + "d ago";
  }

  function getKeyWindow() {
    var app = r_msg2(r_class("UIApplication"), "sharedApplication");
    if (!app || app === "0x0") return null;
    var w = r_msg2(app, "keyWindow");
    return (w && w !== "0x0") ? w : null;
  }

  // ────────────────── Persistence ──────────────────

  var _defaults = null;
  function getDefaults() {
    if (_defaults) return _defaults;
    var suite = allocStr("com.lara.cliphistory");
    _defaults = r_msg2(
      r_msg2(r_class("NSUserDefaults"), "alloc"),
      "initWithSuiteName:", suite
    );
    relStr(suite);
    return _defaults;
  }

  function saveHistory() {
    try {
      var ud = getDefaults();
      var json = JSON.stringify(clipHistory);
      var nsJson = allocStr(json);
      var key = allocStr("history");
      r_msg2(ud, "setObject:forKey:", nsJson, key);
      r_msg2(ud, "synchronize");
      relStr(nsJson);
      relStr(key);
    } catch (e) {
      log("Save error: " + e);
    }
  }

  function loadHistory() {
    try {
      var ud = getDefaults();
      var key = allocStr("history");
      var val = r_msg2(ud, "objectForKey:", key);
      relStr(key);
      if (val && val !== "0x0") {
        var utf8 = r_msg2(val, "UTF8String");
        if (utf8) {
          clipHistory = JSON.parse(utf8);
          log("Restored " + clipHistory.length + " items from disk");
          if (clipHistory.length > 0) lastClip = clipHistory[0].text;
        }
      }
    } catch (e) {
      log("Load error: " + e);
      clipHistory = [];
    }
  }

  // ────────────────── Clipboard Polling ──────────────────

  function pollClipboard() {
    try {
      var pb = r_msg2(r_class("UIPasteboard"), "generalPasteboard");
      if (!pb || pb === "0x0") return;
      var nsStr = r_msg2(pb, "string");
      if (!nsStr || nsStr === "0x0") return;

      var text = r_msg2(nsStr, "UTF8String");
      if (!text || text === lastClip || text === "") return;

      lastClip = text;
      clipHistory.unshift({ text: text, time: Date.now() });
      if (clipHistory.length > MAX_ITEMS) clipHistory.pop();
      saveHistory();
      log("Captured: " + text.substring(0, 50) + (text.length > 50 ? "…" : ""));
    } catch (e) {
      log("Poll error: " + e);
    }
  }

  // ────────────────── Floating Button ──────────────────
  // Creates a draggable UIWindow at the highest window level so it
  // floats above everything including the keyboard. The window is
  // 48×48 with a blur pill and clipboard icon.

  function injectFloatingButton() {
    try {
      // Create a new UIWindow at alert level so it's always on top
      var windowClass = r_class("UIWindow");
      var btnWindow = r_msg2_main(r_msg2(windowClass, "alloc"), "init");
      if (!btnWindow || btnWindow === "0x0") {
        log("Failed to create button window");
        return false;
      }

      // Get a connected scene
      var app = r_msg2(r_class("UIApplication"), "sharedApplication");
      var scenes = r_msg2(app, "connectedScenes");
      var allScenes = r_msg2(scenes, "allObjects");
      var sceneCount = r_msg2(allScenes, "count");
      if (sceneCount > 0) {
        var scene = r_msg2(allScenes, "objectAtIndex:", 0);
        r_msg2_main(btnWindow, "setWindowScene:", scene);
      }

      // Position: right edge, vertically centered
      setFrame(btnWindow, 339, 400, 48, 48);

      // Alert window level (above everything)
      r_msg2_main(btnWindow, "setWindowLevel:", 2000);
      r_msg2_main(btnWindow, "setBackgroundColor:",
        r_msg2(r_class("UIColor"), "clearColor"));
      r_msg2_main(btnWindow, "setTag:", TAG_BUTTON);

      // Blur background pill
      var blurFx = r_msg2(r_class("UIBlurEffect"), "effectWithStyle:", 3);
      var blur = r_msg2_main(
        r_msg2(r_class("UIVisualEffectView"), "alloc"),
        "initWithEffect:", blurFx
      );
      setFrame(blur, 0, 0, 48, 48);
      r_msg2_main(blur, "setUserInteractionEnabled:", false);
      var blurLayer = r_msg2(blur, "layer");
      r_msg2_main(blurLayer, "setCornerRadius:", 24);
      r_msg2_main(blurLayer, "setMasksToBounds:", true);
      if (r_responds(blurLayer, "setCornerCurve:")) {
        var cc = allocStr("continuous");
        r_msg2_main(blurLayer, "setCornerCurve:", cc);
        relStr(cc);
      }

      // Icon image view
      var iconView = r_msg2_main(
        r_msg2(r_class("UIImageView"), "alloc"), "init"
      );
      setFrame(iconView, 10, 10, 28, 28);
      r_msg2_main(iconView, "setImage:", sfImage("list.clipboard.fill", 22));
      r_msg2_main(iconView, "setTintColor:", tintColor);
      r_msg2_main(iconView, "setContentMode:", 1); // scaleAspectFit

      // Shadow on window
      var winLayer = r_msg2(btnWindow, "layer");
      r_msg2_main(winLayer, "setCornerRadius:", 24);
      r_msg2_main(winLayer, "setShadowOpacity:", 0.22);
      r_msg2_main(winLayer, "setShadowRadius:", 10);
      r_msg2_main(winLayer, "setShadowOffset:", makeSize(0, 4));
      r_msg2_main(winLayer, "setShadowColor:", r_msg2(sysColor("black"), "CGColor"));

      // Assemble
      r_msg2_main(btnWindow, "addSubview:", blur);
      r_msg2_main(btnWindow, "addSubview:", iconView);

      // Make visible
      r_msg2_main(btnWindow, "setHidden:", false);
      r_msg2_main(btnWindow, "makeKeyAndVisible");

      buttonInjected = true;
      log("Floating clipboard button injected");
      return true;
    } catch (e) {
      log("Button inject error: " + e);
      return false;
    }
  }

  // Poll for taps on the floating button by checking if it's highlighted/touched
  // Since we can't add a real target-action from JS, we watch the button window's
  // hit state via a polling approach.
  var lastTouchPhase = false;
  function pollButtonTap() {
    try {
      // Find our window by tag across all windows
      var app = r_msg2(r_class("UIApplication"), "sharedApplication");
      var windows = r_msg2(app, "windows");
      var count = r_msg2(windows, "count");

      for (var i = 0; i < count; i++) {
        var win = r_msg2(windows, "objectAtIndex:", i);
        var tag = r_msg2(win, "tag");
        if (tag === TAG_BUTTON) {
          // Check if the window's alpha changed (user touching it = system might
          // adjust). Instead, we use a simpler approach: check if the first
          // responder is inside our window
          var isFocused = r_msg2(win, "isKeyWindow");
          if (isFocused && !lastTouchPhase) {
            // Window became key = user tapped it
            lastTouchPhase = true;
            togglePanel();
            // Give back key window status
            var keyWin = getKeyWindow();
            if (keyWin) r_msg2_main(keyWin, "makeKeyWindow");
          } else if (!isFocused) {
            lastTouchPhase = false;
          }
          break;
        }
      }
    } catch (e) {}
  }

  // ────────────────── History Panel ──────────────────

  function togglePanel() {
    if (panelVisible) {
      dismissPanel();
    } else {
      showPanel();
    }
  }

  function showPanel() {
    var keyWin = getKeyWindow();
    if (!keyWin) return;

    var old = r_msg2_main(keyWin, "viewWithTag:", TAG_OVERLAY);
    if (old && old !== "0x0") r_msg2_main(old, "removeFromSuperview");

    panelVisible = true;
    var screenW = 393;
    var screenH = 852;

    // ── Overlay ──
    var overlay = r_msg2_main(r_msg2(r_class("UIView"), "alloc"), "init");
    r_msg2_main(overlay, "setTag:", TAG_OVERLAY);
    setFrame(overlay, 0, 0, screenW, screenH);
    r_msg2_main(overlay, "setBackgroundColor:",
      r_msg2(r_class("UIColor"), "colorWithWhite:alpha:", 0.0, 0.3));

    // ── Glass panel ──
    var panelW = screenW - 32;
    var itemCount = Math.min(clipHistory.length, 6);
    var panelH = clipHistory.length === 0 ? 220 : Math.min(440, 94 + itemCount * 64);
    var panelX = 16;
    var panelY = (screenH - panelH) / 2 - 20;

    var blurFx = r_msg2(r_class("UIBlurEffect"), "effectWithStyle:", 6);
    var panel = r_msg2_main(
      r_msg2(r_class("UIVisualEffectView"), "alloc"),
      "initWithEffect:", blurFx
    );
    setFrame(panel, panelX, panelY, panelW, panelH);
    var pLayer = r_msg2(panel, "layer");
    r_msg2_main(pLayer, "setCornerRadius:", 24);
    r_msg2_main(pLayer, "setMasksToBounds:", true);
    if (r_responds(pLayer, "setCornerCurve:")) {
      var pcc = allocStr("continuous");
      r_msg2_main(pLayer, "setCornerCurve:", pcc);
      relStr(pcc);
    }

    var content = r_msg2(panel, "contentView");

    // ── Header ──
    var hIcon = r_msg2_main(
      r_msg2(r_class("UIImageView"), "alloc"), "init"
    );
    setFrame(hIcon, 20, 18, 24, 24);
    r_msg2_main(hIcon, "setImage:", sfImage("list.clipboard.fill", 20));
    r_msg2_main(hIcon, "setTintColor:", tintColor);
    r_msg2_main(content, "addSubview:", hIcon);

    var titleLbl = r_msg2_main(
      r_msg2(r_class("UILabel"), "alloc"), "init"
    );
    setFrame(titleLbl, 52, 16, panelW - 130, 28);
    var ts = allocStr("Clipboard");
    r_msg2_main(titleLbl, "setText:", ts);
    relStr(ts);
    r_msg2_main(titleLbl, "setFont:", sysFont(22, 0.7));
    r_msg2_main(titleLbl, "setTextColor:", sysColor("label"));
    r_msg2_main(content, "addSubview:", titleLbl);

    // Count
    var cntLbl = r_msg2_main(r_msg2(r_class("UILabel"), "alloc"), "init");
    setFrame(cntLbl, panelW - 80, 20, 64, 22);
    var cs = allocStr(clipHistory.length + " items");
    r_msg2_main(cntLbl, "setText:", cs);
    relStr(cs);
    r_msg2_main(cntLbl, "setFont:", sysFont(13, 0.4));
    r_msg2_main(cntLbl, "setTextColor:", sysColor("secondaryLabel"));
    r_msg2_main(cntLbl, "setTextAlignment:", 2);
    r_msg2_main(content, "addSubview:", cntLbl);

    // Divider
    var div = r_msg2_main(r_msg2(r_class("UIView"), "alloc"), "init");
    setFrame(div, 16, 52, panelW - 32, 0.33);
    r_msg2_main(div, "setBackgroundColor:", sysColor("separator"));
    r_msg2_main(content, "addSubview:", div);

    // Hint
    var hLbl = r_msg2_main(r_msg2(r_class("UILabel"), "alloc"), "init");
    setFrame(hLbl, 16, 56, panelW - 32, 14);
    var hs = allocStr("Tap floating button to dismiss");
    r_msg2_main(hLbl, "setText:", hs);
    relStr(hs);
    r_msg2_main(hLbl, "setFont:", sysFont(10, 0.4));
    r_msg2_main(hLbl, "setTextColor:", sysColor("quaternaryLabel"));
    r_msg2_main(hLbl, "setTextAlignment:", 1);
    r_msg2_main(content, "addSubview:", hLbl);

    // ── Scroll ──
    var scrollTop = 74;
    var scrollH = panelH - scrollTop - 8;
    var scroll = r_msg2_main(
      r_msg2(r_class("UIScrollView"), "alloc"), "init"
    );
    setFrame(scroll, 0, scrollTop, panelW, scrollH);
    r_msg2_main(scroll, "setAlwaysBounceVertical:", true);

    if (clipHistory.length === 0) {
      var eIcon = r_msg2_main(
        r_msg2(r_class("UIImageView"), "alloc"), "init"
      );
      setFrame(eIcon, (panelW - 48) / 2, 16, 48, 48);
      r_msg2_main(eIcon, "setImage:", sfImage("clipboard", 40));
      r_msg2_main(eIcon, "setTintColor:", sysColor("tertiaryLabel"));
      r_msg2_main(eIcon, "setContentMode:", 1);
      r_msg2_main(scroll, "addSubview:", eIcon);

      var eLbl = r_msg2_main(r_msg2(r_class("UILabel"), "alloc"), "init");
      setFrame(eLbl, 0, 72, panelW, 20);
      var es = allocStr("Nothing copied yet");
      r_msg2_main(eLbl, "setText:", es);
      relStr(es);
      r_msg2_main(eLbl, "setFont:", sysFont(15, 0.4));
      r_msg2_main(eLbl, "setTextColor:", sysColor("tertiaryLabel"));
      r_msg2_main(eLbl, "setTextAlignment:", 1);
      r_msg2_main(scroll, "addSubview:", eLbl);
    } else {
      var yOff = 8;
      var rowH = 56;
      var gap = 6;
      var shown = Math.min(clipHistory.length, MAX_ITEMS);

      for (var i = 0; i < shown; i++) {
        var item = clipHistory[i];
        var rw = panelW - 24;

        var row = r_msg2_main(r_msg2(r_class("UIView"), "alloc"), "init");
        setFrame(row, 12, yOff, rw, rowH);
        r_msg2_main(row, "setBackgroundColor:",
          r_msg2(r_class("UIColor"), "colorWithWhite:alpha:", 0.5, 0.08));
        var rL = r_msg2(row, "layer");
        r_msg2_main(rL, "setCornerRadius:", 14);
        if (r_responds(rL, "setCornerCurve:")) {
          var rc = allocStr("continuous");
          r_msg2_main(rL, "setCornerCurve:", rc);
          relStr(rc);
        }

        var preview = item.text;
        if (preview.length > 70) preview = preview.substring(0, 70) + "…";
        preview = preview.replace(/\n/g, " ↵ ");
        var tLbl = r_msg2_main(r_msg2(r_class("UILabel"), "alloc"), "init");
        setFrame(tLbl, 14, 8, rw - 60, 22);
        var tNS = allocStr(preview);
        r_msg2_main(tLbl, "setText:", tNS);
        relStr(tNS);
        r_msg2_main(tLbl, "setFont:", sysFont(14, 0.4));
        r_msg2_main(tLbl, "setTextColor:", sysColor("label"));
        r_msg2_main(tLbl, "setNumberOfLines:", 1);
        r_msg2_main(row, "addSubview:", tLbl);

        var tmLbl = r_msg2_main(r_msg2(r_class("UILabel"), "alloc"), "init");
        setFrame(tmLbl, 14, 30, rw - 60, 16);
        var tmNS = allocStr(timeAgo(item.time));
        r_msg2_main(tmLbl, "setText:", tmNS);
        relStr(tmNS);
        r_msg2_main(tmLbl, "setFont:", sysFont(11, 0.4));
        r_msg2_main(tmLbl, "setTextColor:", sysColor("tertiaryLabel"));
        r_msg2_main(row, "addSubview:", tmLbl);

        var cBtn = r_msg2_main(r_class("UIButton"), "buttonWithType:", 0);
        setFrame(cBtn, rw - 46, 10, 36, 36);
        r_msg2_main(cBtn, "setImage:forState:", sfImage("doc.on.doc", 14), 0);
        r_msg2_main(cBtn, "setTintColor:", tintColor);
        var cL = r_msg2(cBtn, "layer");
        r_msg2_main(cL, "setCornerRadius:", 10);
        r_msg2_main(cBtn, "setBackgroundColor:",
          r_msg2(tintColor, "colorWithAlphaComponent:", 0.1));
        r_msg2_main(row, "addSubview:", cBtn);

        r_msg2_main(scroll, "addSubview:", row);
        yOff += rowH + gap;
      }

      r_msg2_main(scroll, "setContentSize:", makeSize(panelW, yOff + 12));
    }

    r_msg2_main(content, "addSubview:", scroll);
    r_msg2_main(overlay, "addSubview:", panel);
    r_msg2_main(overlay, "setAlpha:", 1.0);
    r_msg2_main(keyWin, "addSubview:", overlay);

    log("Panel shown — " + clipHistory.length + " items");
  }

  function dismissPanel() {
    panelVisible = false;
    var keyWin = getKeyWindow();
    if (!keyWin) return;
    var ov = r_msg2_main(keyWin, "viewWithTag:", TAG_OVERLAY);
    if (ov && ov !== "0x0") r_msg2_main(ov, "removeFromSuperview");
    log("Panel dismissed");
  }

  // ────────────────── Bootstrap ──────────────────

  log("╔══════════════════════════════════════╗");
  log("║      Clipboard History v1.3.0        ║");
  log("║      iOS 28-style • lara f2          ║");
  log("╚══════════════════════════════════════╝");

  initTintColor();
  loadHistory();

  log("Accent: " + TINT_HEX + " | Max: " + MAX_ITEMS);
  log("Tap the floating clipboard button to open history");

  // Clipboard poll — every 3s
  setInterval(function() { pollClipboard(); }, 3000);

  // Inject floating button — retry until SpringBoard window is ready
  var attempts = 0;
  var injectTimer = setInterval(function() {
    if (injectFloatingButton() || attempts++ > 30) {
      if (attempts > 30) log("Could not inject button after 60s");
      clearInterval(injectTimer);
    }
  }, 2000);

  // Poll for button taps every 400ms (lightweight — just checks isKeyWindow)
  setInterval(function() {
    if (buttonInjected) pollButtonTap();
  }, 400);

  log("Active — clipboard history persists across resprings");
})();
