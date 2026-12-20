# 两个人的小账本

Flutter 情侣记账 App，使用 Supabase Auth 登录，账本、成员、收支记录和修改历史保存在 Supabase。

## 配置 Supabase

1. 在 Supabase Dashboard 的 SQL Editor 执行 `supabase-schema.sql`。首次运行前确认目标项目正确；脚本会创建应用表、RLS 策略、触发器和账本 RPC。
2. 在 **Authentication → URL Configuration → Redirect URLs** 添加：
   `io.supabase.flutter://reset-callback/`
3. 在 **Authentication → Providers → Email** 按需要设置邮箱验证。开启验证时，新用户需先点击验证邮件再登录。
4. 将项目 URL 和 publishable key 放入本机 `.env.json`，格式参照 `.env.json.example`。不要放数据库密码或 `service_role` key。

## 运行

在 `app` 目录执行：

```powershell
flutter pub get
flutter run --dart-define-from-file=.env.json
```

情侣双方分别注册后，一人创建账本并分享邀请码，另一人登录后输入邀请码加入。

## 发布

发布构建也要传入同一配置：

```powershell
flutter build apk --release --dart-define-from-file=.env.json
```

密码重置使用 Android 深度链接 `io.supabase.flutter://reset-callback/`。Android Manifest 已声明对应回调和联网权限。
