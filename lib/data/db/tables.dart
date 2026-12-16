import 'package:drift/drift.dart';

/// অ্যাপ সেটিংস: সাধারণ key-value টেবিল (ভাষা, থিম, অ্যাপ লক ইত্যাদি)।
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// প্রজেক্ট: প্রতিটির নিজস্ব ফোল্ডার ও ইনস্ট্রাকশন থাকবে (M5-এ পূর্ণ ব্যবহার)।
class Projects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get folderPath => text().nullable()();
  TextColumn get instructions => text().nullable()();
  TextColumn get defaultModelRef => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// চ্যাট (কনভারসেশন)।
class Chats extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withDefault(const Constant('New chat'))();
  IntColumn get projectId => integer().nullable().references(Projects, #id)();
  TextColumn get modelRef => text().nullable()();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// মেসেজ: role = 'user' | 'assistant' | 'system' | 'tool'।
/// meta-তে পরে thinking টেক্সট, tool-call চিপের ডেটা ইত্যাদি JSON আকারে থাকবে (M4)।
class Messages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get chatId => integer().references(Chats, #id)();
  TextColumn get role => text()();
  TextColumn get content => text()();
  TextColumn get meta => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// AI প্রোভাইডার মেটাডেটা। API কী কখনো এখানে থাকবে না —
/// কী থাকবে flutter_secure_storage-তে, শুধু তার reference এখানে (M2)।
class ProviderConfigs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get baseUrl => text()();
  TextColumn get apiFormat => text().withDefault(const Constant('openai'))();
  TextColumn get apiKeyRef => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// শিডিউল করা টাস্ক (M8-এ রানার যোগ হবে)।
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get prompt => text()();
  TextColumn get scheduleKind => text()(); // once | daily | weekly | custom
  TextColumn get scheduleSpec => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get nextRunAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// টোকেন ও খরচের হিসাব (M3)।
class UsageLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get chatId => integer().nullable()();
  TextColumn get providerName => text()();
  TextColumn get modelRef => text()();
  IntColumn get tokensIn => integer().withDefault(const Constant(0))();
  IntColumn get tokensOut => integer().withDefault(const Constant(0))();
  RealColumn get costUsd => real().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// স্মার্ট মেমরি (tiered): প্রতিটি মেমরিতে ৩ স্তরের কনটেন্ট থাকে —
/// l0Index (১ লাইনের index), l1Overview (২–৩ লাইনের gist), l2Content (পুরো markdown)।
/// র‍্যাঙ্কিংয়ের জন্য category/importance/accessCount মেটাডেটাও রাখা হয়।
class Memories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('topic'))();
  TextColumn get l0Index => text()();
  TextColumn get l1Overview => text().withDefault(const Constant(''))();
  TextColumn get l2Content => text()();
  IntColumn get importance => integer().withDefault(const Constant(3))();
  IntColumn get accessCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// স্কিলের মেটাডেটা (M6)। আসল SKILL.md ফাইল ডিস্কে থাকবে।
class Skills extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get slug => text().unique()();
  TextColumn get title => text()();
  TextColumn get folderPath => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
