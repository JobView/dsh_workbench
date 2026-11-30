# dsh_workbench：上游同步与扩展管理

> 本仓库是 [weiwenhao/dudu](https://github.com/weiwenhao/dudu) 的 fork，用来在上游基础上做我们自己的扩展。
> 上游更新很快（0.1.0 → 0.3.0 只用了 9 天，5 个版本），所以「怎么跟上上游」和「怎么加东西不挡路」都写在这里。

| 项目 | 值 |
| :-- | :-- |
| 我们的仓库 | `JobView/dsh_workbench`（fork） |
| 上游项目 | `weiwenhao/dudu`（MIT） |
| 当前基线 | `upstream/main @ 9f8b1ac`（v0.3.0，2026-11-28） |
| 本地工作树 | `~/work/deepseek_plugins/dsh_workbench`（唯一的树，不开 worktree） |
| 巡检脚本 | `scripts/workbench/upstream-report.sh` |
| 我们的插件身份 | `leng-hihi` / 包名 `dsh-leng-hihi` / 数据 `~/.dsh/leng-hihi` / 端口 `3175`（见 §8） |
| 文档建立 | 2026-11-30 |

---

## 0. 速查

| 想干什么 | 命令 |
| :-- | :-- |
| 看上游有没有更新 | `scripts/workbench/upstream-report.sh` |
| 连每个提交碰了哪些文件一起看 | `scripts/workbench/upstream-report.sh --files` |
| 同步完成、验证通过后前移基线 | `scripts/workbench/upstream-report.sh --accept` |
| 类型检查 | `npm run typecheck` |
| 代码规范 | `npm run lint` |
| 跑某个单测文件 | `node --experimental-strip-types --test tests/<文件>.test.ts` |
| 重建界面 bundle | `npm run client:build` |
| 打包插件 | `npm run package:desktop` |
| 装到本机 Desktop（热更新） | `npm run desktop:update`（**不要在 DSH 任务里跑**，见 §7） |

---

## 1. 三个仓库的关系

```
weiwenhao/dudu  (upstream，只读，只看不改)
      │  git fetch upstream
      ▼
 mirror/upstream  ── merge / cherry-pick ──►  main  ── git push ──►  origin
 (本地纯镜像：只快进)                          (我们的主线)        JobView/dsh_workbench
```

| 名字 | 类型 | 用途 | 我们能不能写 |
| :-- | :-- | :-- | :-- |
| `upstream` | remote → `weiwenhao/dudu` | 上游原始项目，唯一的「好东西来源」 | 只 fetch，绝不 push |
| `origin` | remote → `JobView/dsh_workbench` | 我们自己的 fork | 可以 push |
| `main` | 本地分支 | 我们的开发主线，扩展都提交在这里 | 是 |
| `mirror/upstream` | 本地分支 | 上游**已发布**提交的纯镜像，永远只快进 | 否（只在同步时前移） |
| `feat/<topic>` | 临时分支 | 一次性的较大改动，做完合回 main | 是 |

为什么要一个 `mirror/upstream`：它把「上游到哪儿了」和「我们改了什么」分开。
任何时刻 `git diff mirror/upstream..main` 就是我们全部的差异化改动，一眼看得完；同步时也只需要对着这一条基线合并。

---

## 2. 上游档案（记录原项目）

**是什么。** DSH 之上的多智能体协作工作台：一个插件（`host/dudu-plugin/` + `host/`）加上 iOS / Android 原生 App。
看板管任务、会话管智能体、收集器管信息、定时任务派活、小组件自定义仪表盘。

**规模（v0.3.0）。** `host/` 约 42.6k 行 `.mjs`；`host/dudu-plugin/ui/` 约 20.2k 行界面；`tests/` 约 38.3k 行、162 个测试文件；插件目录 350 个文件 / 4.4 MB。

**发版节奏。**

| tag | 日期 |
| :-- | :-- |
| v0.1.0 | 2026-11-19 |
| v0.1.1 | 2026-11-23 |
| v0.2.0 / v0.2.1 | 2026-11-25 |
| v0.3.0 | 2026-11-28 |

平均三到五天一个版本，而且是一个人在推。**这意味着我们的同步节奏要跟上：至少每周一次，上游发新 tag 时再加一次。**

**上游的分支习惯（决定我们怎么同步）。**

- 所有开发在 `releases/<版本>` 分支上，不直接在 main 上开发。
- 一个版本做完，squash 合并进 `main`，提交信息形如 `Release 0.3.0 (#19)`。
- 所以：`main` = 已发布；`releases/*` = 在途。squash 之后，release 分支的历史和 main 不同，**但内容可能与 main 完全一致**（巡检脚本会把这两种情况分开说）。
- 结论：**我们始终以 `upstream/main` 为基线合并**；`releases/*` 只用来看「接下来会来什么」，不要直接合进来。

**观察渠道（按性价比排序）。**

1. `README.md` —— 产品是什么、这一版有什么功能。
2. `docs/`（35 篇）—— 设计、踩坑、兼容性记录。很多「为什么这么做」只在里面。
3. `AGENTS.md` —— 上游给自己定的产品规则和工程禁令，能看出他们的取舍。
4. `git log --oneline` —— 提交标题写得很实，一眼看出改了什么。
5. `tests/` —— 行为契约；看测试改动就知道哪块行为变了。

**已经确认值得关注的上游做法**（从代码里读出来的，不是猜测）：

- 单一 inject 声明区分「必需/可选」服务，可选服务用 `ctx.get` 惰性降级；
- 界面操作与 Agent 工具共用一套 handler（`dudu_capabilities` / `dudu_execute`），并有测试守着覆盖率；
- 长轮询 3 秒自杀，避免掐住宿主自身的更新通道；
- 深度休眠释放闲置会话的 harness 进程；
- 已发布 App 的请求/返回形状用 fixture 冻结，只增不改。

---

## 3. 目录与分支约定

**唯一的树。** 工作就在 `dsh_workbench/` 里做。不开 worktree、不做多个拷贝（上游 AGENTS.md 明令禁止，我们也沿用：多份拷贝最后都会变成没人管的孤儿）。

**分支。**

| 分支 | 生命周期 | 规则 |
| :-- | :-- | :-- |
| `main` | 长期 | 我们的主线；可随时提交、随时推送 |
| `mirror/upstream` | 长期 | 只有 `--accept` 会移动它，永远等于某次 `upstream/main` |
| `feat/<topic>` | 短期 | 大改动（跨十几个文件）先在这里做，review 完 squash 回 main |

**提交信息。** 我们的提交一律带 `[FORK]` 前缀，正文写清楚「为什么改、和上游哪块有关」：

```
[FORK] 加 xx 路由，供我们自己的面板读数据

上游在 host/dudu-plugin/index.mjs 的 registerRoute 一段之后插入；
同步上游时这处是唯一的锚点，冲突了就照着这行重放。
```

这样 `git log --grep=[FORK]` 就是我们的改动清单，`git log --oneline mirror/upstream..main` 也不会混进上游提交。

---

## 4. 扩展：往哪加、怎么加

### 三条原则

1. **能新建文件，就不改上游文件。** 上游改过的文件越少，同步时冲突越少。
2. **必须改的地方，一处一行，并打 `[FORK]` 标记。** 标记就是冲突时的路标。
3. **界面优先走插槽（`ctx.slots`），不要靠 DOM 选择器。** 上游会改 DOM，插槽相对稳定。

### 落点表

| 想加的东西 | 放哪 | 要动的上游文件 | 冲突面 |
| :-- | :-- | :-- | :-- |
| 后端能力 / 新接口 | 新建 `host/workbench/*.mjs` | `host/dudu-plugin/index.mjs` 里初始化 + `registerRoute`（1~5 行） | 小 |
| 新的 Agent 工具 | 新建 `host/workbench/tools.mjs` | `host/assistant/home/tools.mjs` 返回数组里拼进去（1 行） | 小 |
| 新的界面页面 / 面板 | 新建 `host/dudu-plugin/ui/workbench/` | `ui/entry.jsx` 导出（1 处）+ `client.js` 用插槽挂上（1 处） | 中 |
| 仪表盘小组件（我们自己用） | 运行时目录 `~/.dsh/dudu/home/widgets/*.mjs` | **不用改代码** | 无 |
| 仪表盘小组件（要内置） | `ui/widgets/` + 注册表 | `ui/widgets/index.js` 的 REGISTRY | 中 |
| 连接器 / 收集器 / 定时任务 | 直接用产品已有功能 | 不用改代码 | 无 |
| 改上游已有行为 | 尽量收在一处 | 视情况 | 大：同步时重点复核 |

`[FORK]` 标记的写法：

```js
// [FORK] 2026-11-30：挂 workbench 的路由（同步时这一处要对齐上游的 registerRoute 段）
registerRoute(ctx, { path: "/api/workbench/ping", fetch: ping });
```

### 我们的代码放哪

```
host/workbench/            我们自己的宿主逻辑（新建）
host/dudu-plugin/ui/workbench/   我们自己的界面（新建，从 ui/entry.jsx 导出）
docs/workbench/            这份文档 + 我们自己的设计记录
scripts/workbench/         我们自己的运维脚本（巡检等）
```

命名统一用 `workbench`，和 `dudu` 的上游代码在目录上一眼分得开。

---

## 5. 定期巡检

### 一条命令

```sh
scripts/workbench/upstream-report.sh          # 看有没有新东西
scripts/workbench/upstream-report.sh --files  # 外加每个提交碰了哪些文件
```

输出分三段：

1. **已发布线**：`mirror/upstream..upstream/main` 之间有没有新提交。有的话列出提交、改动规模、改到的目录。
2. **开发线**：最新的 `upstream/releases/*` 和已发布版本差什么（只参考，等它发布再合）。若显示「内容与已发布一致」，说明上游刚 squash 完，还没开新分支。
3. **我们的分叉**：`main` 相对基线多了多少提交、工作区有没有没提交的东西。

### 频率

- **每周固定一次**（比如周一）。
- **上游发新 tag 时**再来一次（`git fetch --tags` 之后看 `v` 号变了没有）。
- 我们自己有大改动要动上游文件之前，先巡检一次，避免撞车。

### 看到更新之后怎么判断

| 上游改动的类型 | 我们怎么办 |
| :-- | :-- |
| 数据安全、崩溃、隐私、权限修复 | **立刻合**，不等排期 |
| DSH 新版本兼容（`inject`、服务签名变化） | **立刻合**，否则我们迟早起不来 |
| 上游自己的产品决策（文案、手机端、界面布局） | 一般**不合**，除非我们也受影响 |
| 大重构（一个提交动几十个文件） | **先不合**，评估我们的 `[FORK]` 会被打碎多少，必要时自己重写 |
| `AGENTS.md` / `docs/` 里的方法论 | 读，不进代码 |

---

## 6. 合并上游

### 三种方式，按场景选

**A. 整批合并（默认）** —— 上游发了新版本、`main` 上有较多新东西：

```sh
git fetch upstream --tags
git checkout main
git merge upstream/main          # 冲突看下一节
npm ci && npm run typecheck && npm run lint
# 验证通过后再前移基线：
scripts/workbench/upstream-report.sh --accept
```

**B. 摘单个提交** —— 上游某个修复我们等不及下一个版本：

```sh
git cherry-pick <sha>            # 只拾这一个，基线不动
```

**C. 手工重写** —— 上游重构了我们改过的文件，冲突大到不值得解：

先读上游的新写法，把它当成新基线，再把我们的 `[FORK]` 逻辑按新品重写一遍。避免「为了保住旧代码」而扭曲上游结构。

### 冲突处理

1. `git diff --name-only --diff-filter=U` 看冲突文件，先找有没有 `[FORK]` 标记 —— 有标记的地方就是我们自己动的手。
2. 上游结构变了的，**以上游为准**，然后把我们的逻辑重新贴上去；不要反过来。
3. 解完冲突先 `npm run typecheck`，再跑相关单测，最后才 `git commit`。
4. 台账记一行（§9）。

---

## 7. 同步之后必须跑的验证

| 改了什么 | 至少跑什么 |
| :-- | :-- |
| 纯后端 / 数据 | `npm run typecheck` + 相关 `tests/*.test.ts` |
| 动了界面 `ui/` | 上面 + `npm run client:build` + 在隔离 DSH 里点一遍 |
| 动了插件入口 / 路由 | 上面 + `npm run package:desktop` 能打包通过 |
| 动了和手机端交互的代码 | 先别动：那部分有已发布 App 的兼容契约 |

两条从上游 AGENTS.md 沿用下来的规矩：

- **e2e 不自动跑**：`npm run test:e2e` 只有明确要跑的时候才跑（它会起真实的 `dsh web`）。
- **`npm run desktop:update` 不要在 DSH 任务里跑**：热更新会重启插件、断掉所有 Claude / Codex 会话，正在跑的任务会把这次更新掐死。要在终端里单独执行。

---

## 8. 身份：我们已经改名为 `leng-hihi`（2026-11-30 已执行）

上游插件叫 `dudu` / `dsh-dudu`；我们叫 **`leng-hihi`**。两边可以同时装在一台机器上而不打架：

| 项目 | 上游 dudu | 我们 leng-hihi |
| :-- | :-- | :-- |
| 插件 id | `dudu` | `leng-hihi` |
| npm 包名 | `dsh-dudu` | `dsh-leng-hihi` |
| 数据目录 | `~/.dsh/dudu` | `~/.dsh/leng-hihi` |
| 端口 | `3170` | `3175` |

改到的文件（每处都有 `[FORK]` 标记）：

| 文件 | 改了什么 |
| :-- | :-- |
| `host/dudu-plugin/package.json` | `name` 改 `dsh-leng-hihi`；repository / homepage / bugs 指向我们的 fork |
| `host/dudu-plugin/cordis.patch.yml` | `id: leng-hihi`、`name: dsh-leng-hihi` |
| `host/dudu-plugin/client.js` | 客户端注册 id（**必须等于包名**，有测试守着）、客户端插件名、面板的 `PANEL_ID` |
| `host/dudu-plugin/index.mjs` | `export const name`、数据目录、默认端口、日志前缀 |
| `host/dudu-plugin/locale/{zh,en}.json` | 插件列表里显示的名字 |
| `host/dudu-control.mjs`、`host/native-server.mjs` | 端口 3170 → 3175 |
| `host/assistant/project.mjs` | 嘟嘟家目录的默认位置 |
| `host/desktop-runtime.mjs` | 包身份校验 |
| `scripts/update-desktop.mjs` | 打包产物名、安装路径、运行目录，并把 `dudu` / `dsh-dudu` 列为要移除的旧名 |
| `scripts/package-desktop.mjs` | 打包时的加载自检（`plugin.name`）、zip 包名与临时目录名 |
| `tests/desktop-update.test.ts`、`tests/e2e/harness.mjs`、`tests/client-build.test.ts` | 跟着改的测试夹具与断言 |
| `examples/dudu-widget/` | 小组件示例的 peer 依赖和 import |

**已安装（2026-11-30）。** 用打包产物装进 DSH 的 desktop profile：

```sh
"/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh" \
  plugin --profile desktop add "file:$PWD/.local/release/dsh-leng-hihi-0.3.0.tgz"
```

装完 DSH 自己完成了 *profile 校准*（`package.json` 的 `dsh.profile.bundles` 里出现 `dsh-leng-hihi`），插件当场加载，不用重启：端口 3175 在监听，`~/.dsh/leng-hihi/runtime.json` 有回执，`diagnostics/startup.jsonl` 里 `/api/dudu/*` 全是 200。这个依赖指向 `.local/release/` 里的 tarball，**删掉 .local 就得重装**；开发期也可以改成 `link:` 安装。

**老数据怎么过来。** 新旧目录是两份数据，装上新插件之前（或之后）拷一次就行，旧的留着当备份：

```sh
mkdir -p ~/.dsh/leng-hihi && cp -a ~/.dsh/dudu/. ~/.dsh/leng-hihi/
```

**品牌文案（2026-11-30）。** 显示名统一成「嗨嗨 / HiHi」：界面文案、嘟嘟的提示词、手机端字符串、设置页都换过了（`host/` 264 处中文 + 96 处英文，测试 86 处）；内部名字（`dudu_*` 工具、`/api/dudu/*`、`.dudu` 作用域、`data-dudu-*` 属性）保持不动。**图标保持上游原图**——插件里的宠物形象没换，图标跟着宠物走才一致。

**故意没改的**（内部名字，改了既没收益又制造冲突）：

- `/api/dudu/*` 路由、`dudu_capabilities` / `dudu_execute` 等工具名；
- `.dudu` 的 CSS 作用域、`dudu:` 开头的 window 事件、`DUDU_*` 环境变量；
- 领域语义里的 `actor: 'dudu'`、`source: 'dudu'`（指"嘟嘟这个助理干的"，不是插件身份）。

哪天要彻底改名，再单独开一轮，别和同步上游混在一起。

**同步上游时的注意点。** 身份相关的 8 个文件里，`package.json`、`cordis.patch.yml`、`locale/*.json`、`client.js` 上游改得很偶尔，冲突"改回 `dsh-dudu` 就完了"；真正要盯的是 `scripts/update-desktop.mjs`（上游常改安装流程，容易冲掉我们的包名和旧名清理列表）。

---

## 9. 同步台账

每次同步都在这里加一行。**「没拉的东西」比「拉了的东西」更重要** —— 半年后回来看，能知道自己当时为什么跳过。

| 日期 | 上游版本 / 提交 | 方式 | 拉进来了什么 | 没拉 / 推迟及原因 | 验证 |
| :-- | :-- | :-- | :-- | :-- | :-- |
| 2026-11-30 | v0.3.0 / `9f8b1ac` | 建立基线 | fork 建立，`mirror/upstream` 指向 v0.3.0；加入巡检脚本和本文档 | — | 仅脚本自测 |

记录格式：

```
| 2026-12-07 | v0.3.1 / abc1234 | merge | 深度休眠的进程回收修复；DSH 0.2.2 投影兼容 | 跳过：手机端 UI 调整（我们不用） | typecheck + lint + 4 个相关单测 |
```

---

## 10. 待定

1. **`AGENTS.md`（已加 `[FORK]` 段，可回退）。** 顶部加了一段说明：分支与同步以本文档为准，后文上游规则里发版流程不适用、工程纪律沿用。它是上游改得比较勤的文件，每次同步可能冲突一次，解法就是保住顶部这段、其余以上游为准。
2. **要不要独立发布。** 若只是自己用，不用发 npm；若要和原版并存，就得改名（§8）。
3. **e2e 策略。** 上游的 e2e 会装真实 `dsh web`，我们改过的部分要不要补一条？
4. **功能清单。** 我们的扩展具体做什么还没定；定下来之后，把每条落在 §4 的哪个格子里记在 `docs/workbench/` 下面。
5. **上游的 GitHub Actions 还在。** `.github/workflows/release.yml` 打 `v*` tag 时会发布 `dsh-dudu` 到 npm——我们不发 tag 就没事，但如果哪天要用，必须先改包名/scope 或改成只打包；`.github/workflows/e2e.yml` 在 push 到 main 时跑，推到 fork 上同样会触发，可以在 fork 的 Actions 里关掉。
