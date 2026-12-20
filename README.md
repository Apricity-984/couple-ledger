# 情侣账本

一个用 Flutter 和 Supabase 构建的双人共享记账 App。两个人可以加入同一本云端账本，记录日常收入与支出，并查看分类、付款成员和时间维度的统计。

## 功能

- 邮箱注册、登录、记住密码和邮件重置密码
- 创建共享账本、通过邀请码加入、邀请伴侣和修改账本名称
- 新增、编辑、删除和恢复收入或支出记录
- 按天查看流水，或通过月历选择日期；支持按日和按月查看汇总
- 分类统计支持饼图、柱状图和折线图，可按付款成员筛选
- 查看分类支出明细、付款成员和记录修改历史
- 删除采用软删除，可在“已删除”筛选中恢复记录
- Android 与 iOS 启动图标和中文应用名称

## 技术栈

- Flutter / Dart
- Supabase Auth
- Supabase PostgreSQL、Row Level Security 和数据库函数
- Flutter Secure Storage，用于可选的本机记住密码

## 项目结构

```text
.
├── app/
│   ├── lib/                       # Flutter 界面、账本状态和日历
│   ├── android/                   # Android 工程
│   ├── ios/                       # iOS 工程
│   ├── test/                      # Flutter 测试
│   ├── assets/brand/              # 应用品牌图片
│   ├── supabase-schema.sql        # 新 Supabase 项目的完整初始化脚本
│   ├── supabase-rename-ledger.sql # 已有项目的账本改名迁移
│   └── .env.json.example          # 本地配置格式示例
├── LICENSE                        # MIT License
└── README.md
```

## 环境要求

- Flutter SDK，Dart 版本需符合 `app/pubspec.yaml` 中的约束
- Android：Android SDK 和 Android Studio（或等效的 Android 构建环境）
- iOS：macOS、Xcode 和 Apple 开发工具链
- 一个 Supabase 项目

确认 Flutter 环境：

```bash
flutter doctor
```

## 配置 Supabase

### 新建 Supabase 项目

1. 在 Supabase Dashboard 创建项目。
2. 打开 **SQL Editor**，运行 [`app/supabase-schema.sql`](app/supabase-schema.sql)。脚本会创建用户资料、账本成员、账本、收支记录和审计记录相关的表、索引、策略、触发器及数据库函数。
3. 在 **Authentication → URL Configuration → Redirect URLs** 添加：

   ```text
   io.supabase.flutter://reset-callback/
   ```

4. 在 **Authentication → Providers → Email** 中按需配置邮箱验证。启用验证后，用户需要先完成邮件验证再登录。
5. 从项目的 API 设置取得 Project URL 和 Publishable key（旧项目也可能显示 anon key）。

### 已有 Supabase 项目

如果数据库已经按 `supabase-schema.sql` 初始化过，只需在 SQL Editor 运行一次 [`app/supabase-rename-ledger.sql`](app/supabase-rename-ledger.sql)，以启用修改账本名称功能。无需为这个改动重跑完整初始化脚本。

### 本地环境文件

在 `app/` 目录复制 `.env.json.example` 为 `.env.json`，再填入自己的项目 URL 和 Publishable/anon key：

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
  "SUPABASE_ANON_KEY": "YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY"
}
```

`.env.json` 已被 Git 忽略，不要提交到仓库。

## 运行

在仓库根目录执行：

```bash
cd app
flutter pub get
flutter run --dart-define-from-file=.env.json
```

在连接的 Android 设备上运行前，启用开发者选项和 USB 调试，并确认设备已被 Flutter 识别：

```bash
flutter devices
flutter run -d <device-id> --dart-define-from-file=.env.json
```

注册两个账号后，一位用户创建账本并分享邀请码，另一位登录后输入邀请码加入。

## Android 打包

### 生成可直接安装的 APK

```bash
cd app
flutter build apk --release --dart-define-from-file=.env.json
```

产物位置：

```text
app/build/app/outputs/flutter-apk/app-release.apk
```

可将 APK 复制到 Android 手机安装，或在已连接设备时运行：

```bash
flutter install
```

### 生成 Google Play 上传包

```bash
cd app
flutter build appbundle --release --dart-define-from-file=.env.json
```

产物位置：

```text
app/build/app/outputs/bundle/release/app-release.aab
```

发布到 Google Play 前，请按 Flutter 官方 Android 发布流程配置自己的上传密钥和签名。不要把 keystore、`key.properties` 或签名密码提交到 Git。

## iOS 打包

iOS 构建需要 macOS 和 Xcode。进入 `app/ios/Runner.xcworkspace`，在 Xcode 配置签名团队和 Bundle Identifier 后构建；也可以在 macOS 上运行：

```bash
cd app
flutter build ios --release --dart-define-from-file=.env.json
```

## 安全说明

- Supabase 客户端只使用 Project URL 和 Publishable/anon key；数据库访问由 RLS 策略约束。
- **不要**在 App 配置或公开仓库中放入数据库密码、Supabase `service_role` key、个人访问令牌或发布签名文件。
- 用户账本数据和邀请码是个人信息。不要公开真实数据库导出、备份、邀请码或账户资料。
- `.env`、`app/.env.json`、Android 本机路径和构建产物均已加入忽略规则。

## 许可证

本项目按 [MIT License](LICENSE) 发布。
