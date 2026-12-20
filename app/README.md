# Flutter 客户端

本目录包含“情侣账本”的 Flutter Android/iOS 客户端。项目概览、Supabase 初始化、环境配置、运行、打包与安全说明请查看仓库根目录的 [`README.md`](../README.md)。

## 快速运行

在本目录准备好 `.env.json` 后执行：

```bash
flutter pub get
flutter run --dart-define-from-file=.env.json
```

`.env.json` 的格式参照本目录下的 [`.env.json.example`](.env.json.example)。

## 数据库脚本

- [`supabase-schema.sql`](supabase-schema.sql)：新 Supabase 项目的完整初始化脚本。
- [`supabase-rename-ledger.sql`](supabase-rename-ledger.sql)：已完成初始化的项目启用账本改名功能时运行一次。

不要把本地 `.env.json`、数据库密码或 Supabase `service_role` key 提交到版本库。
