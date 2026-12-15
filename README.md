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

## M2–M10: সম্পূর্ণ ফিচার (কী কী কাজ করে)

- **M2 Providers**: OpenAI-compatible ও Gemini স্ট্রিমিং, মাল্টি-প্রোভাইডার, `/models` ফেচ, সংযোগ পরীক্ষা — API কী শুধু Keystore-এ
- **M3 Chat polish**: স্ট্রিমিং উত্তর, প্ল্যান কার্ড + টুল চিপ, মেসেজ কপি/Regenerate, ফাইল অ্যাটাচমেন্ট (টেক্সট-জাত ফাইল), 429/5xx-এ **provider fallback + exponential backoff**, কনটেক্সট বড় হলে auto-summarization
- **M4 Hermes core**: SOUL প্রম্পট, Plan→Act→Observe→Verify এজেন্ট লুপ, পারমিশন গেট (deny-list: rm -rf /, mkfs, fork bomb…), ৩ ধাপের autonomy (Ask everything / Smart / Full-auto)
- **M5 Projects/Files/Terminal**: আসল ফাইল এডিটর, টার্মিনাল (Android-এ /system/bin/sh), git টুল (PAT ইনজেকশন + আউটপুট রিড্যাকশন), GitHub REST টুল
- **M6 Memory/Skills/MCP**: মার্কডাউন মেমরি (keyword retrieval), SKILL.md স্কিল লোডার (৩টি স্টার্টার স্কিল), Streamable HTTP MCP ক্লায়েন্ট, `<memory_save>/<skill_save>` distillation
- **M7 Phone automation**: AccessibilityService দিয়ে ট্যাপ/সোয়াইপ/টাইপ/স্ক্রিন-পড়া, NotificationListener দিয়ে নোটিফিকেশন পড়া-উত্তর দেওয়া, অ্যালার্ম/ক্যালেন্ডার/SMS/কল — সব ডিফল্টে ask-পারমিশন
- **M8 Scheduler**: once/daily/weekly/custom টাস্ক, WorkManager headless রান (অ্যাপ বন্ধ থাকলেও), ফলাফল নতুন চ্যাটে + লোকাল নোটিফিকেশন, `schedule_task` টুল
- **M9 On-device models**: GGUF ডাউনলোডার (প্রগ্রেস/pause/Range-resume/delete)
- **M10 Hardening**: সিক্রেট রিড্যাকশন ইউটিল, স্মার্ট head+tail ট্রাংকেশন, বান্ধব bn/en এরর বার্তা, Advanced settings-এ SOUL প্রম্পট সম্পাদনা

## সৎ সীমাবদ্ধতা (এই বিল্ডে যা হয় না)

- **অন-ডিভাইস মডেল চালানো**: মডেল ফাইল নামানো যায়, চালাতে নেটিভ llama.cpp প্লাগইন লাগবে (Try বোতাম সেটাই জানায়)
- **ছবি/PDF অ্যাটাচমেন্ট পড়া**: টেক্সট-জাত ফাইল পড়া যায়; বাইনারি কনটেন্ট এই বিল্ডে পার্স হয় না
- **ভয়েস ইনপুট**: আইকন আছে, ইঞ্জিন এখনো নেই (coming soon দেখায়)
- **টার্মিনাল**: Android-এর সীমিত /system/bin/sh — proot/Ubuntu নয়
- **ব্যাকগ্রাউন্ড রান**: OEM ব্যাটারি-অপ্টিমাইজেশন রান থামাতে পারে; ask-ধর্মী টুল ব্যাকগ্রাউন্ডে deny হয়
