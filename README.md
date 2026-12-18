# 云盘搜藏 (Pan Collector) — iOS 聚合网盘搜索与收集 App

基于 Flutter 开发，专为 **iOS 自签使用** 优化的多平台云盘资源聚合搜索、本地收藏库管理与一键转存工具。

## 核心功能

1. **多平台云盘聚合搜索（对接 PanSou）**
   - 兼容 [PanSou](https://github.com/fish2018/pansou) `/api/search` 接口规范（支持 `merged_by_type` 与 `results`）。
   - 支持按网盘类型筛选（夸克 / 阿里 / 百度 / UC / 115 / 迅雷 / 123 等）、自动识别提取码与网盘类型。
   - 内置演示模式，未配置 PanSou 地址前即可体验完整流程。
2. **本地资源库（功能 1）**
   - 本地 SQLite 持久化存储，自动按分享链接去重。
   - 支持自定义分类、标签、提取码与备注编辑。
   - 支持单个/批量链接有效性检测，以及一键清理已失效链接。
3. **多网盘一键转存（功能 2）**
   - 内置 **夸克网盘**（Cookie）、**阿里云盘**（Refresh Token）、**百度网盘**（Cookie）转存适配器。
   - 支持自定义目标保存目录、转存记录追踪、失败一键重试，以及转存后自动收藏入库。

## 如何生成未签名 `.ipa` 并装到 iPhone

由于编译 iOS `.ipa` 必须使用 macOS + Xcode，本项目已内置 GitHub Actions 云端自动构建脚本：

1. 在 GitHub 上新建一个仓库（公开或私有均可）。
2. 在本目录（`pan_collector`）执行推送：
   ```bash
   git init
   git add .
   git commit -m "feat: initial Pan Collector iOS app"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库的 **Actions** 页面，等待 `Build iOS Unsigned IPA` 运行完成（约 3~5 分钟）。
4. 在构建结果底部的 **Artifacts** 中下载 `PanCollector-unsigned-ipa`，解压得到 `PanCollector-unsigned.ipa`。
5. 使用你的签名工具（如 **TrollStore 巨魔 / AltStore / SideStore / Sideloadly / 爱思助手 / 个人或企业证书**）签名并安装到 iPhone。

## 使用配置说明

- **PanSou 服务地址**：在 App 的「设置」页填入你的 PanSou 地址（如 `http://192.168.1.10:8888` 或公网域名），点击「测试连通性」验证通过后关闭「演示模式」即可。
- **一键转存账号**：
  - **夸克网盘**：浏览器登录 `pan.quark.cn`，F12 复制请求头里的完整 `Cookie`，目录 FID 根目录填 `0`。
  - **阿里云盘**：登录 `alipan.com`，在浏览器控制台执行 `JSON.parse(localStorage.token).refresh_token` 获取 Refresh Token，目录 File ID 根目录填 `root`。
  - **百度网盘**：登录 `pan.baidu.com`，复制包含 `BDUSS` 与 `STOKEN` 的完整 `Cookie`，目标路径填 `/云盘搜藏`（需先在网盘内建好该目录）。
