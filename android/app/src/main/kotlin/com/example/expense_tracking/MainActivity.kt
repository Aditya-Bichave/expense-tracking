package com.example.expense_tracking

import io.flutter.embedding.android.FlutterFragmentActivity

// local_auth shows its biometric prompt in a fragment, so a plain
// FlutterActivity makes every unlock attempt fail.
class MainActivity : FlutterFragmentActivity()
