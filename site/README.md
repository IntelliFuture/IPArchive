# IPArchive product website

IPAHelper 的产品介绍与 macOS 下载页面，使用 Vue 3、TypeScript 与 Vite 构建。

## 开发

```bash
pnpm install
pnpm dev
```

## 构建

```bash
pnpm build
```

macOS 下载地址目前是占位链接，集中定义在 `src/App.vue` 顶部的 `DOWNLOAD_URL`。

## 品牌资源

网站使用的 `public/app-icon.png` 来自 macOS App 的
`../Sources/IPAHelper/Assets.xcassets/AppIcon.appiconset/icon_512x512.png`。重新生成 App Icon 后，请同步更新网站中的这份文件。
