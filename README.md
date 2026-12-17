# JR挑片铺

本地挑片工具：在浏览器里直接读取相机存储卡，按日期分组、组内并排对比、三档删除（只删 RAW / 只删 JPG / 两种都删）、回收站 14 天自动清理。**原图不上传，全程在本机处理。**

## 直接在网页上用

https://3149690366-create.github.io/JR-photo-picker/dist/

第一次打开需要联网加载资源；装成桌面 App（Chrome / Edge 地址栏右侧的安装图标）后，资源会缓存在本地，之后断网也能打开。

## 下载软件版

- Windows 便携版（45 MB，解压即用）：https://gitee.com/cheyu0101/jr-photo-picker/releases/download/v1.0.0/JR-photo-picker-1.0.0-windows-portable.zip
- Mac 启动包（2.5 MB）：https://gitee.com/cheyu0101/jr-photo-picker/releases/download/v1.0.0/JR-photo-picker-1.0.0-mac.zip
- 全部版本：https://gitee.com/cheyu0101/jr-photo-picker/releases（Gitee 国内直连，约 2 MB/s）

Windows 版解压后双击「启动JR挑片铺.bat」即可；Mac 版按压缩包内的说明操作。

## 目录说明

| 路径 | 作用 |
| --- | --- |
| `dist/` | 网页版产物，GitHub Pages 直接托管这个目录 |
| `build.mjs` | 构建脚本，从桌面版源码里抽取界面并生成 `dist/` |
| `serve.ps1` | 本地静态服务器（`-Port`、`-NoBrowser`、`-Build` 三个参数） |
| `publish.ps1` | 一键构建 + 提交 + 推送（GitHub + Gitee 镜像），推完 Pages 自动重新部署 |
| `release.ps1` | 发安装包：建 Gitee 发行版 + 传 zip + 改下载链接，双击 `发版.bat` 即可 |
| `发布.bat` / `发版.bat` / `启动JR挑片铺.bat` / `设置仓库.bat` | 上面几个脚本的中文快捷入口 |

## 更新流程

改完源码后双击 `发布.bat`（或执行 `pwsh -File publish.ps1`），它会自动构建、提交并推送到本仓库，GitHub Pages 在几十秒内自动更新线上版本。

> 注意：本仓库只包含网页版（`pwa`）这一部分。桌面版母版源码 `sorter.py` 不在仓库内，因此 clone 本仓库无法重新生成 `dist/`。
