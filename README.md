# JRA 每周出马表

Windows 图形工具，按父、母父、马主、生产者和牝系查询 JRA 本期正式出马表，合并后导出 CSV。支持立即查询和每周定时运行。

## 使用方法

1. 下载 [v0.2.1 ZIP](https://github.com/WisteriaChestnut/jra-weekly-racecard/archive/refs/tags/v0.2.1.zip)，解压到固定目录，再双击 `启动.cmd`。工具使用 Windows PowerShell。牝系查询还使用 Windows 的 `curl.exe`。
2. 按需要编辑马名和机构名单。查询牝系时，在「牝系始祖」栏每行填写一个日文牝马名或 netkeiba 档案链接。想单独查牝系时，可以清空马名和机构名单。
3. 选择保存位置，然后点击「立即获取」。要自动运行，选择星期和本地时间，再点击「启用 / 更新定时」。默认时间为每周五 19:00。定时运行需要电脑开机联网且当前 Windows 账号保持登录。

可用 `ビハインドザマスク` 试用牝系查询。工具从 netkeiba 沿女儿分支建立后代名单，再以日文马名逐匹查询出马表，并以母名核对同名马。牝系覆盖范围取决于 netkeiba 公开的产驹资料。

某个产驹分支重试后仍无法读取时，工具继续查询其他分支，另存带「部分结果」后缀的 CSV，并在窗口底部和 `last-run.txt` 列出未读取的分支。再次获取时会重试这些分支。

## CSV 输出

同一日期、赛马场、场次和马名合并为一行，保留全部命中条件。记录按日期、赛马场、场次和马号排序，未公布马号的排在同场末尾。牝系命中包含始祖、相隔代数、从出走马到始祖的母链及血统来源。CSV 使用带 BOM 的 UTF-8 编码。

出马表来自 [southzone](https://southzone.sakura.ne.jp/jra/)，血统资料来自 [netkeiba](https://db.netkeiba.com/)。

## 版本

- [v0.2.1](https://github.com/WisteriaChestnut/jra-weekly-racecard/tree/v0.2.1) 支持按马名查询时直接跳转到档案页，并在个别牝系分支读取失败时保留已确认的结果。
- [v0.2.0](https://github.com/WisteriaChestnut/jra-weekly-racecard/tree/v0.2.0) 在原有工具上加入牝系查询。
- [v0.1.0](https://github.com/WisteriaChestnut/jra-weekly-racecard/tree/v0.1.0) 支持按父、母父、马主和生产者查询，以及每周定时导出。

## 许可证

项目采用 [MITNC-1.0](LICENSE)（`LicenseRef-MITNC-1.0`）。第三方网站的数据仍适用其各自的使用条款。
