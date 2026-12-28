# JRA 每周出马表

Windows 图形工具，按查询条件整理 JRA 出马表、结果表和特别登录表。支持每周定时导出 CSV，也可以把查询结果保存为一张完整的 PNG。

## 安装

- 下载 [最新源码 ZIP](https://github.com/WisteriaChestnut/jra-weekly-racecard/archive/refs/heads/main.zip) 可使用本文所述功能。历史发布包见 [GitHub Releases](https://github.com/WisteriaChestnut/jra-weekly-racecard/releases)。
- 解压到本机目录，双击 `启动.cmd`。升级时保留 `settings.json`。窗口右上角有内置使用说明。
- 需要 Windows PowerShell 5.1。牝系查询还需要 Windows 自带的 `curl.exe`。

## 查询与导出

1. 在需要的栏位填写日文关键词，每行一个。任一条件命中即收录，空栏不参与。父、母父和机构栏预填原有的 12 个马名与 3 个机构名，可用「恢复默认名单」重置查询条件。
2. 如需查询牝系，展开「牝系始祖」，输入日文马名或 netkeiba 档案链接。粘贴链接后，窗口会显示核对结果。
3. 在「输出与定时」选择输出类型及 CSV 文件夹，然后点击「立即获取」。

| 输出类型 | 数据与字段 |
| --- | --- |
| 出马表 | 网站当前公布的出马名单，包含枠号、马号和骑师等字段 |
| 结果表 | 网站当前公布的赛果，包含名次、人气排名和完赛时间。部分血统字段按网站提供情况留空 |
| 特别登录表 | 特别赛报名名单，尚无骑师、枠号和马号 |

三种表各自缓存 10 分钟，可勾选「重新下载」跳过缓存。CSV 写入所选文件夹下的同名子目录，以 UTF-8 BOM 编码保存。同场同马只保留一行，同时保留所有命中条件。未能确认部分查询时，会另存带「部分结果」标记的文件。

手动导出完成后会自动打开预览。结果表前三名分别以金、银、铜色标记。点击「导出全图」可将预览表格的全部记录保存为一张 PNG。

## 每周定时与日志

「立即获取」使用本次界面条件。点击「保存设置」才会更新下次启动和定时运行使用的设置。启用定时前请确认已保存星期、时间和输出类型。关闭定时会禁用原任务，保留其触发器。定时运行需要电脑开机联网，当前 Windows 账号保持登录。

每次运行的日志保存在 `logs`，可从左栏打开。`last-run.txt` 保留最近一次运行结果。

## 源码

| 文件 | 职责 |
| --- | --- |
| `JRA.ps1`、`Desktop.ps1` | 启动、图形界面和定时任务 |
| `Settings.ps1`、`ReportModes.ps1` | 设置、默认名单和三种表的字段 |
| `Bulk.ps1`、`Lineage.ps1` | 采集、缓存和马匹身份核对 |
| `Search.ps1`、`Export.ps1` | 筛选、去重和 CSV 导出 |
| `Preview.ps1`、`PreviewImage.ps1` | 预览窗口和 PNG 导出 |
| `RunState.ps1` | 运行进度、取消和日志 |

赛事资料来自 [southzone](https://southzone.sakura.ne.jp/jra/)，血统资料来自 [netkeiba](https://db.netkeiba.com/)。第三方资料适用各自的使用条款。项目源码采用 [MITNC-1.0](LICENSE)。
