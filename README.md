# পাঁচবিবি ব্যাডমিন্টন টুর্নামেন্ট — Vercel + Supabase ডেপ্লয় গাইড

## ফাইল কাঠামো

```
badminton-app/
├── index.html          মূল ওয়েবসাইট (Supabase-যুক্ত)
├── config.js           Supabase URL ও anon key
├── logo.png            আপনার লোগো (নিজে যোগ করুন)
├── vercel.json         Vercel কনফিগ
└── supabase/
    └── schema.sql      ডেটাবেস টেবিল, RLS নিয়ম, Realtime সেটআপ
```

## ধাপ ১: Supabase প্রজেক্ট

1. supabase.com-এ নতুন প্রজেক্ট তৈরি করুন।
2. **SQL Editor** খুলে `supabase/schema.sql` ফাইলের পুরো কনটেন্ট পেস্ট করে **Run** দিন।
3. **Authentication → Users → Add user → Create new user** দিয়ে অ্যাডমিনের ইমেইল ও পাসওয়ার্ড দিন (Auto Confirm টিক দিন)।
4. তৈরি হওয়া ইউজারের **UID** কপি করুন এবং SQL Editor-এ চালান:

   ```sql
   insert into public.admins (user_id) values ('এখানে-UID-বসান');
   ```

5. **Project Settings → API** থেকে `Project URL` ও `anon public` key কপি করুন।

## ধাপ ২: config.js সেট করুন

`config.js` খুলে নিচের দুটি মান বসান:

```js
window.APP_CONFIG = {
  SUPABASE_URL: 'https://xxxxx.supabase.co',
  SUPABASE_ANON_KEY: 'eyJhbGciOi...'
};
```

> `service_role` key কখনও এই ফাইলে বা ফ্রন্টএন্ডে দেবেন না।

## ধাপ ৩: Vercel-এ ডেপ্লয়

**পদ্ধতি A — GitHub দিয়ে (সুপারিশকৃত):**
1. এই ফোল্ডারটি একটি GitHub রিপোজিটরিতে আপলোড করুন।
2. vercel.com → **Add New → Project** → রিপোজিটরি সিলেক্ট করুন।
3. Framework Preset: **Other**, Build Command ও Output Directory খালি রাখুন।
4. **Deploy** চাপুন। প্রতিবার GitHub-এ পুশ করলে স্বয়ংক্রিয়ভাবে আপডেট হবে।

**পদ্ধতি B — Vercel CLI দিয়ে:**
```bash
npm i -g vercel
cd badminton-app
vercel --prod
```

## ধাপ ৪: লোগো

`logo.png` ফাইলটি `index.html`-এর পাশে রাখুন। না থাকলে সাইট নিজে থেকে ডিফল্ট লোগো দেখাবে।

## গুরুত্বপূর্ণ নোট

- **অ্যাডমিন লগইন:** আগের `1234` PIN আর নেই। এখন Supabase ইমেইল/পাসওয়ার্ড দিয়ে লগইন হয়। ডেটা শুধু লগইন করা অ্যাডমিনই বদলাতে পারে, তাই ওয়েবসাইট খোলা থাকলেও কেউ স্কোর বা তথ্য বদলাতে পারবে না।
- **দল নিবন্ধন:** নিবন্ধনগুলো `registrations` টেবিলে জমা হয়। Supabase Dashboard → **Table Editor → registrations** থেকে দেখতে পাবেন। (চাইলে পরে অ্যাডমিন প্যানেলে তালিকা দেখানোর ফিচার যোগ করা যাবে।)
- **রিয়েল-টাইম:** অ্যাডমিন স্কোর বদলালে সব দর্শকের স্ক্রিনে সাথে সাথে আপডেট হবে।
- **ছবি/লোগো:** বর্তমানে আপলোড করা ছবি ডেটাবেসে Base64 হিসেবে সংরক্ষিত হয়। কয়েকটি ছোট লোগোর জন্য ঠিক আছে, তবে অনেক বড় ছবির জন্য Supabase Storage ব্যবহার করা ভালো।
- **Tailwind CDN:** এটি প্রোডাকশনের জন্য সুপারিশকৃত নয়। ট্র্যাফিক বাড়লে Tailwind CLI দিয়ে build করা উচিত।

## সমস্যা হলে

| সমস্যা | সমাধান |
|---|---|
| "সেভ ব্যর্থ" বার্তা আসে | অ্যাডমিন হিসেবে লগইন আছে কি না, এবং `admins` টেবিলে UID যোগ হয়েছে কি না দেখুন |
| লগইন হয় না | Authentication → Users-এ ইউজার আছে কি না ও Auto Confirm করা হয়েছে কি না দেখুন |
| স্কোর রিয়েল-টাইমে আপডেট হয় না | SQL-এর `alter publication supabase_realtime` লাইনটি Run হয়েছে কি না দেখুন |
| ব্রাউজার কনসোলে `APP_CONFIG` undefined | `config.js` ফাইলটি `index.html`-এর একই ফোল্ডারে আছে কি না দেখুন |
