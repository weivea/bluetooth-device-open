# BT 外设（开源纯蓝牙版）静态官网

本目录是 **BT 外设（`io.github.weivea.bluetooth-devices-open`，GPL-3.0 开源纯蓝牙版）** 的独立静态网站，零外部依赖、原生适配深浅色模式与中英双语（默认跟随浏览器语言，支持 `?lang=zh` / `?lang=en`），可直接用于填写开源版 App Store Connect 所需的全部公开 URL：

| App Store Connect 字段 | 对应页面 | 说明 |
| --- | --- | --- |
| **Marketing / Website URL** | `index.html` | 纯蓝牙 BLE HID 产品主页 + 开源 Windows「BT 外设助手」下载与校验 |
| **Privacy Policy URL** | `privacy.html` | 极简纯蓝牙隐私政策（仅前台蓝牙权限、零后台模式、零数据收集、如实披露只读 iTunes Lookup 更新检测） |
| **Support URL** | `support.html` | 纯蓝牙配对引导、Windows 双端删配对与「BT 外设助手」排错、iPadOS / Android 提示与 GitHub Issues |

## 本地预览

```bash
python3 -m http.server -d docs/site 18766
```

## 上线配置（单点修改 `SITE_CONFIG`）

所有外部链接集中在 `docs/site/i18n.js` 顶部的 `SITE_CONFIG`（`appStoreUrl`、`siblingSiteUrl`、`winHelperMirrorUrl`、`supportEmail`）；留空时页面会自动隐藏未启用链接或显示简洁状态徽章，无需修改 HTML。

## 零 Pipeline 部署方式

- **GitHub Pages（最推荐，公开仓库免费，直接可看）**：在仓库 `Settings → Pages → Build and deployment → Source` 选择 **`Deploy from a branch`**，分支选 **`main`**、目录选 **`/docs`** 并保存即可（已内置 `docs/.nojekyll` 与 `docs/index.html` 瞬时跳转至 `./site/`，约 1 分钟后即可直接访问 `https://weivea.github.io/bluetooth-device-open/`）；
- **Cloudflare Pages 直接上传**：打开 Cloudflare Dashboard → Workers & Pages → Pages → Upload assets，直接拖入 `docs/site/`（或执行 `npx wrangler pages deploy docs/site`），无需任何 CI Pipeline。
