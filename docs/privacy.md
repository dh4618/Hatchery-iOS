---
title: Privacy policy
permalink: /privacy/
---

# Hatchery privacy policy

*Effective 1 December 2026. For the Hatchery apps on iPhone and Android.* · [中文](#zh)

Hatchery is a daily task app: the day's tasks turn into stars, stars into eggs, and eggs
into pets. What you put in it is used to run the app and for nothing else. Hatchery has no
ads, no analytics and no tracking, and sells nothing about you to anyone.

## If you don't sign in

Signing in is optional. Until you do, everything — your goals, your tasks, what you've
ticked, and your pets — is kept only on your phone, and the app sends none of it anywhere.
Your phone's own backup (iCloud Backup, or Android's backup) may include it, as it does for
other apps, under Apple's or Google's terms.

## If you sign in

Signing in keeps your tasks and pets the same on all your devices. For that, Hatchery uses
[Firebase](https://firebase.google.com), a service run by Google, which keeps:

- **Your account**, in Firebase Authentication: your email address; your name, if Apple or
  Google shares it when you sign in with them; and, with Google, the link to your profile
  picture. If you chose to hide your email from Apple, the address is the private relay
  address Apple gives the app. With an email and a password, Firebase stores the password
  only in a form that can't be read back. Firebase also records when the account was made
  and when it last signed in.
- **What you put in the app**, in Cloud Firestore: your goals, tasks, repeats and presets,
  what you ticked or skipped and when, and your stars, eggs, pets and room. Each phone also
  gets a random ID that the app makes up, so that each one's copy of your pets can be told
  apart; it isn't connected to the phone itself.

Only your account can read or write your data through the app: the database's rules turn
every other account away. As the operator of the Firebase project, the developer can reach
it, and doesn't use it for anything but keeping the app working. Like any online service,
Google's servers see your device's IP address when it connects. Firebase keeps a copy of
your data on each device you sign in on, so the app works offline. How Google handles data
in Firebase is set out in
[Firebase's privacy and security information](https://firebase.google.com/support/privacy).

When you sign in with Apple or Google, they know that you signed in to Hatchery, under
[Apple's](https://www.apple.com/legal/privacy/) or
[Google's](https://policies.google.com/privacy) own privacy policy.

If you make an account with an email address, Firebase emails you to confirm the address,
and to reset your password when you ask. Hatchery sends no other email.

## What it's used for

Only to run the app: to sign you in, and to show the same tasks and pets on every device you
sign in on. It isn't used for advertising, profiling or analytics, and it isn't sold or
shared. Google keeps it on Hatchery's behalf, as Firebase, and no one else gets it.

## Backups you make

**Export**, in Settings, makes a copy of your data as text or a file, only when you ask, and
it goes only where you put it.

<a id="delete-account"></a>

## Deleting your account

- **In the app:** Settings → **Delete account** deletes your account and everything in it,
  on every device. You sign in once more to confirm.
- **Without the app:** ask the developer, using the contact details on Hatchery's App Store
  or Google Play page, and say which email address your account uses. Your account and
  everything in it will be deleted within 30 days, and you'll get a reply when it's done.

Deleting removes your account from Firebase Authentication and all your data from Cloud
Firestore. Google may take a little longer to clear it from Firebase's own backups.

If you signed in with Apple, the iPhone app also disconnects Hatchery from your Apple Account
when you delete. If it can't — and the Android app can't — it tells you, and you can remove
Hatchery yourself in your Apple Account settings, under **Sign in with Apple**.

**Signing out** isn't deleting: your account and your data stay, and the phone starts empty
until you sign in again. If you never signed in, deleting the app deletes everything it
kept.

## Changes

If this policy changes, the new version will be posted here with a new date.

## Contact

For questions about this policy or your data, use the contact details on Hatchery's App
Store or Google Play page.

---

<a id="zh"></a>

# 孵化屋（Hatchery）隐私政策

*自 2026 年 12 月 1 日起生效。适用于 iPhone 和 Android 上的孵化屋应用。*

孵化屋是一款每日任务应用：每天完成的任务变成星星，星星换成蛋，蛋孵出宠物。你在应用里记下的内容只用于让应用运行，不作他用。孵化屋没有广告、没有统计分析、没有追踪，也不会把你的任何信息卖给任何人。

## 不登录时

登录是可选的。登录之前，你的一切——目标、任务、完成记录和宠物——都只保存在你的手机上，应用不会把它们发送到任何地方。手机自身的备份（iCloud 云备份或 Android 备份）可能会像对其他应用一样包含这些内容，适用 Apple 或 Google 的条款。

## 登录后

登录后，你的任务和宠物会在所有设备上保持一致。为此，孵化屋使用由 Google 运营的服务 [Firebase](https://firebase.google.com)，它会保存：

- **你的账户**（Firebase Authentication）：你的邮箱地址；Apple 或 Google 在你登录时提供的姓名；使用 Google 登录时，还有你的头像链接。如果你选择对 Apple 隐藏邮箱，这里保存的是 Apple 提供给应用的中转邮箱地址。使用邮箱和密码时，Firebase 只以无法还原的形式保存密码。Firebase 还会记录账户的创建时间和最近一次登录的时间。
- **你在应用里记下的内容**（Cloud Firestore）：目标、任务、重复任务和预设，你在哪天完成或跳过了什么，以及你的星星、蛋、宠物和房间。每台手机还会有一个由应用随机生成的编号，用来区分各台手机上的宠物副本；它与手机本身没有关联。

通过应用，只有你的账户能读写你的数据：数据库的规则会拒绝其他所有账户。作为 Firebase 项目的运营者，开发者能够访问这些数据，但除了维持应用正常运行外不会将其用于任何用途。和所有在线服务一样，你的设备连接时，Google 的服务器会看到它的 IP 地址。Firebase 会在你登录的每台设备上保留一份数据副本，所以离线时应用也能使用。Google 如何处理 Firebase 中的数据，见 [Firebase 的隐私与安全说明](https://firebase.google.com/support/privacy)。

使用 Apple 或 Google 登录时，它们会知道你登录了孵化屋，这适用 [Apple](https://www.apple.com/legal/privacy/) 或 [Google](https://policies.google.com/privacy) 各自的隐私政策。

如果你用邮箱创建账户，Firebase 会发邮件确认你的邮箱地址，并在你要求时发送重置密码的邮件。孵化屋不会发送其他邮件。

## 用途

只用于运行应用：让你登录，并在你登录的每台设备上显示相同的任务和宠物。不用于广告、用户画像或统计分析，不出售，也不分享。Google 作为 Firebase 代孵化屋保存这些数据，除此之外没有任何人能得到它们。

## 你自己做的备份

设置中的**导出**会在你要求时，把你的数据复制成文本或文件，只存放到你选择的地方。

## 删除你的账户

- **在应用中**：设置 → **删除账户**，会删除你的账户及其中的所有内容（所有设备上）。你需要再登录一次来确认。
- **不使用应用**：通过孵化屋在 App Store 或 Google Play 页面上的联系方式联系开发者，并告知你的账户所用的邮箱地址。你的账户及其中的所有内容会在 30 天内删除，完成后你会收到回复。

删除会从 Firebase Authentication 中移除你的账户，并从 Cloud Firestore 中移除你的所有数据。Google 从 Firebase 自身的备份中清除这些数据可能还需要一些时间。

如果你使用 Apple 登录，删除账户时 iPhone 应用还会断开孵化屋与你的 Apple 账户的关联。如果无法断开（Android 应用无法断开），应用会告诉你，你可以在 Apple 账户设置的“通过 Apple 登录”中自行移除孵化屋。

**退出登录**不等于删除：你的账户和数据都会保留，重新登录之前手机上会是空的。如果你从未登录，删除应用就会删除它保存的所有内容。

## 变更

如果本政策有变更，新版本会发布在这里，并注明新的日期。

## 联系方式

对本政策或你的数据有疑问，请通过孵化屋在 App Store 或 Google Play 页面上的联系方式联系开发者。
