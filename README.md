# Seek Hunter 🏹

**Personal, mobile-first AI agent app for Android** — ChatGPT/Claude-স্টাইল ডার্ক মিনিমাল UI সহ, Hermes-স্টাইল স্বয়ংক্রিয় চিন্তা-কাঠামো ব্রেইন।

> ব্যক্তিগত ব্যবহারের অ্যাপ (Play Store-এর জন্য নয়)।

## বর্তমান অবস্থা: M1 — Foundation ✅

| কী আছে | কী নেই (আসছে) |
| :--- | :--- |
| ডার্ক মিনিমাল থিম (`#0B0F19` + নীল/বেগুনি অ্যাকসেন্ট), লাইট থিম অপশন | AI প্রোভাইডার ও চ্যাট (M2) |
| বাম স্লাইড ড্রয়ার + `Chat \| Files \| Terminal` ট্যাব কাঠামো | Hermes agent লুপ (M4) |
| বাংলা/ইংরেজি লোকালাইজেশন (অ্যাপে সুইচযোগ্য) | ফাইল/টার্মিনাল স্যান্ডবক্স (M5) |
| Drift (SQLite) ডেটাবেজ — চ্যাট, মেসেজ, প্রজেক্ট, প্রোভাইডার, টাস্ক, মেমরি, স্কিল টেবিল | মেমরি/স্কিল UI (M6) |
| Secure storage (Android Keystore) wrapper | ফোন অটোমেশন (M7) |
| অ্যাপ লক (ফিঙ্গারপ্রিন্ট/পিন) | ব্যাকগ্রাউন্ড টাস্ক (M8) |
| ৪-ধাপের অনবোর্ডিং (ভাষা → প্রোভাইডার → পারমিশন → লক) | অন-ডিভাইস মডেল (M9) |

## ফোনে APK ইনস্টল করার সহজ উপায় (কম্পিউটার ছাড়া)

1. GitHub-এ এই রিপোর **Actions** ট্যাবে যান।
2. **Build Android APK** workflow চালু থাকলে প্রতি push-এ নতুন APK তৈরি হয়।
3. শেষ run-এ ঢুকে **Artifacts → seek-hunter-apk** ডাউনলোড করুন।
4. ফোনে ফাইলটি খুলে ইনস্টল করুন ("Unknown sources" অনুমতি দিতে হবে)।

## কম্পিউটার থেকে চালাতে চাইলে

```bash
flutter pub get
flutter run            # ফোন/এমুলেটর কানেক্ট থাকলে
flutter test           # টেস্ট
flutter build apk      # APK তৈরি
```

## প্রযুক্তি

- Flutter (Dart) + Riverpod
- Drift (SQLite) লোকাল ডেটাবেজ
- flutter_secure_storage (Android Keystore) — API কী শুধু এখানে
- local_auth — অ্যাপ লক
- Android min SDK 26

## মাইলস্টোন প্ল্যান

M1 Foundation → M2 Providers → M3 Chat polish → M4 Hermes Agent Core → M5 Projects & Sandbox → M6 Memory/Skills/MCP → M7 Phone Automation → M8 Background & Scheduling → M9 On-device Models → M10 Hardening
