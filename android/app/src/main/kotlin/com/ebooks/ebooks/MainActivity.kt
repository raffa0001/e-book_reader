package com.ebooks.ebooks

import io.flutter.embedding.android.FlutterFragmentActivity

// FlutterFragmentActivity, not FlutterActivity: required by flutter_readium
// (its Readium navigator view crashes under FlutterActivity).
class MainActivity : FlutterFragmentActivity()
