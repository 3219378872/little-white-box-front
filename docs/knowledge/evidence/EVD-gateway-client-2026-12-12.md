---
id: EVD-gateway-client-2026-12-12
layer: evidence
title: Gateway 客户端、会话与流式事件回归
status: active
result: passed
owner: agent
scope: [static, unit, browser]
observed_commit: 04f2ad1ff0b6aea712171dbcd27e11410e2781a6
updated_at: '2026-12-12'
external_upstream:
- little-white-box-content-community@fd4769c543344b41f81933f30aefb5713b146124:SPEC-community-core
commands:
- make check BACKEND_API="$BACKEND_API"
- make test-coverage
- |
  mapfile -t browser_files < <(rg -L --files-without-match "dart:(io|ffi)" test -g "*_test.dart" | sort)
  flutter test --platform chrome --no-pub --reporter expanded "${browser_files[@]}"
- make build-web TARGET=lib/main.dart
- >-
  flutter build web --release -t lib/main_mock.dart --no-web-resources-cdn
  --dart-define=FLUTTER_WEB_CANVASKIT_URL=/canvaskit/ --output="$TMPBASE/mock-web"
- python3 -m http.server 43004 --bind 127.0.0.1 --directory "$TMPBASE/mock-web"
- BROWSER_BASE_URL=http://127.0.0.1:43004 BROWSER_OUTPUT_DIR="$TMPBASE/mock-result" node tools/assistant_browser_check.mjs
artifacts:
- docs/knowledge/evidence/assets/gateway-client-2026-12-12/validation-summary.json
coverage:
- requirements: [FQ-002, FQ-003, FX-059]
  paths: [lib, test, tools, vendor/sdk_source, Makefile, pubspec.yaml, pubspec.lock, analysis_options.yaml, web, android]
---

# 客户端契约和事件流

`BACKEND_API` 指向上游提交的 `app/gateway/openapi.yaml`。两份 SDK 重生成比对通过。
浏览器检查使用本机 Chromium 和 Playwright，从单独的终端启动静态文件服务。
Dart VM 通过 890 项测试，Chrome 通过可在 Web 编译的 114 个文件中的 881 项测试。
工具测试通过 46 项。两个 Web release 入口均构建成功。

- [平台](../implementation/IMP-client-platform.md)验证大整数标识的原始 JSON 数字、路径和回传，
  以及非法成功体、认证拒绝、换号和临时故障。迟到的响应不能清理新会话。
- [助手](../implementation/IMP-assistant-client.md)验证跳过未知事件、提前断线报错、终止事件后
  停止接收，以及等待中和接收中的主动取消。浏览器交互使用本地 Mock 入口，桌面亮色、移动亮色和
  移动暗色均能回答问题、查看引用原帖并返回，两张来源卡片没有重复。
- 额外交互检查在 390 和 1366 像素宽度下完成新增记忆、取消修改、保存修改、删除和撤销。
  自动化测试另覆盖了跨账号撤销、重复撤销和旧版本冲突。

本页不覆盖真实网关、设备或外部模型服务。
