# Things (Local Android / Flutter)

基于 Flutter + Drift (SQLite) + Riverpod 复刻的纯本地 **Things 3** 风格待办管理应用。

## 已实现功能（中等难度完整版）

- **完整 Things 3 GTD 层级**：`Area（领域）→ Project（项目）→ Heading（标题分组）→ To-Do（待办）→ Checklist（子清单）` + `Tag（标签）`
- **全部 7 个核心视图**：
  - 收件箱（Inbox）
  - 今天（Today，含「今晚 This Evening」独立分区与截止日期提醒）
  - 计划（Upcoming，未来 7 天按日展开 + 后续月份日程）
  - 随时（Anytime）
  - 某天（Someday，虚线复选框）
  - 日志簿（Logbook，按完成月份归档）
  - 废纸篓（Trash，支持恢复与清空）
- **Things 3 标志性交互与视觉**：
  - 点击任务卡片**原地浮起展开编辑**（标题、备注、子清单增删勾选、标签、何时、截止日期、重复、移动、删除）
  - 项目进度**饼图圆环（Pie Chart）**
  - 左滑/右滑快捷操作（何时 / 移动 / 删除）与长按拖拽排序
  - **重复任务引擎**：支持「按计划定期（含指定星期）」与「完成后间隔」，勾选完成后自动生成下一次待办并保留子清单与标签
  - **全局快速查找（Quick Find）**
  - **本地提醒通知**（`flutter_local_notifications`）
  - **本地 JSON 备份与恢复**（导出文件 / 复制剪贴板 / 导入恢复）
  - **浅色 / 深色 / 跟随系统** 主题
- **未来自建同步预留**：全表采用 UUID 主键、分数排序 `sortOrder`、`updatedAt` 与软删除 `deletedAt`。

## 运行与打包 Android APK

```powershell
# 1. 进入项目目录
cd D:\project\things_clone

# 2. 获取依赖（如未将 flutter 加入 PATH，请使用 D:\weapon\flutter\flutter\bin\flutter.bat）
D:\weapon\flutter\flutter\bin\flutter.bat pub get

# 3. 运行单元测试与组件测试
D:\weapon\flutter\flutter\bin\flutter.bat test

# 4. 打包 Android APK（需先配置 Android SDK，见 flutter doctor）
D:\weapon\flutter\flutter\bin\flutter.bat build apk --release
```

打包完成后的 APK 位于 `build\app\outputs\flutter-apk\app-release.apk`。
