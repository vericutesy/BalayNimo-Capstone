import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';

Widget panoramaWeb(String html, Key key) => HtmlElementView.fromTagName(
      key: key,
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as JSObject;
        final style = frame.getProperty<JSObject>('style'.toJS);
        style.setProperty('border'.toJS, 'none'.toJS);
        style.setProperty('width'.toJS, '100%'.toJS);
        style.setProperty('height'.toJS, '100%'.toJS);
        frame.setProperty('srcdoc'.toJS, html.toJS);
      },
    );