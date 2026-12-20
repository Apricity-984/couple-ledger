# 两个人的小账本 App

Flutter Android/iOS 客户端源码位于 [`app/`](app/)。它使用 Supabase Auth 和 PostgreSQL API，不需要自定义域名。

首次配置、数据库安全策略、运行及打包步骤见 [`app/README.md`](app/README.md)。

Supabase 客户端使用 Project URL 和 Publishable/anon key；不要把数据库密码或 service role key 放进 App。
