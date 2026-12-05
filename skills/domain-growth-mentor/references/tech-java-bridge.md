# Java 工程师跨栈心智模型对照手册

> 供 `domain-growth-mentor` 技能按需查阅：把 TypeScript/Node.js、现代前端、SQLite/PG、Electron、Python/Agent 映射回 Java / MySQL / Netty / WebSocket / RocketMQ 心智模型，并标出本质差异与核心避坑点。

---

## 1. TypeScript & Node.js vs Java

| 维度 | Java 心智模型 | TypeScript / Node.js 真相 | 本质差异与避坑点 |
|---|---|---|---|
| **类型系统** | 编译期+运行期强类型（JVM 字节码保留类型，可反射 `instanceof` / Jackson 反序列化强校验） | TS 是**结构类型（鸭子类型）且仅存在于编译期**。编译成 JS 后类型信息 100% 擦除 | **最大坑**：`req.body as UserDto` 只骗过编译器，运行时字段缺了或类型错了完全不报错！外部 HTTP/IPC/JSON 入参必须用 `zod` 做运行时校验（等价 Hibernate Validator） |
| **联合类型与空安全** | `Enum` + `@Nullable` + `Optional<T>` | `"idle" \| "ready" \| "error"` 字面量联合、`T \| undefined`、`?.` / `??` | **避坑**：`a \|\| b` 会把 `0`、`""`、`false` 当成假值覆盖掉，表默认值必须用 `a ?? b`（只判 `null/undefined`） |
| **并发模型** | 多线程 + 线程池（BIO/NIO） | **单线程 EventLoop**（和 Netty 的 `EventLoop` 极其相似）+ libuv 异步 IO | **最大坑**：不要在业务主流程调用长耗时同步方法或死循环，否则单线程被占满，所有请求/定时器全部卡死 |
| **异步编程** | `CompletableFuture` / 回调 | `Promise` + `async / await` + `AsyncGenerator`（异步流生成器） | **避坑**：忘记 `await` 会变成“发后不管且异常吞没”；`for await (const frame of stream)` 本质上是在单线程里按序消费异步推过来的每一帧数据 |
| **模块体系** | Maven 包 + `import` | CommonJS（`require`）与 ESM（`import ... from "./x.js"`）并存 | **避坑**：TS 开启 `NodeNext/ESM` 时，源码写的是 `.ts`，但 `import` 路径常要写 `.js` 扩展名（因为编译产物互引）；入口判断 `import.meta.url === file://${argv[1]}` 在 Windows 路径必挂，必须用 `pathToFileURL(argv[1]).href` |
| **异常体系** | 受检异常 + RuntimeException | `throw` 任意值（不一定是 `Error`），`try/catch` 无类型过滤 | **避坑**：禁止写空 `catch {}`（静默吞错）；统一用 `err instanceof Error` 或自定义错误类收口成结构化错误码 |

---

## 2. React / Vue / Next.js vs 后端模板与状态思维

| 维度 | Java 服务端 / 早期 JSP-Vue 印象 | 现代 React / Next.js 真实机制 | 设计与编码避坑点 |
|---|---|---|---|
| **UI 与数据的关系** | 手动操作 DOM 或拼模板 | **声明式 UI**：`UI = f(state)`。状态变了，框架自动算出最小 DOM 差异重绘 | **核心准则**：别再想着“拿到某个 div 改它的文字”，而是修改状态变量，让页面自己重新计算出来 |
| **组件状态与函数重跑** | 对象实例字段（`this.count` 一直挂在堆上） | React 函数组件每次渲染都会**重新执行一遍函数**，`useState` 把值存在组件外部挂钩上 | **最大坑（闭包陷阱）**：在 `useEffect` / `setTimeout` / WebSocket 回调里读到的 `state` 可能是“上次渲染时的旧快照”（stale closure）。回调里需要最新值时用函数式更新 `setX(prev => ...)` 或 `useRef` |
| **副作用 (`useEffect`)** | `@PostConstruct` / 监听器 | 渲染完成后的同步副作用，支持返回清理函数（断连/取消定时器） | **避坑**：异步请求或监听没写 cleanup 清理，组件切换后还会回调改状态导致内存泄漏或串台 |
| **Next.js App Router** | 前后端不分离模板 vs 纯 SPA | 同时有 **Server Component（服务端跑，可直连库但不能用浏览器 API）** 和 **`"use client"`（浏览器端跑）** | **避坑**：桌面端本地应用（如 Electron）通常只把 Next/React 当纯客户端前端构建，注意区分代码跑在 Node 端还是浏览器端（浏览器端没有 `fs`/`path`） |

---

## 3. SQLite & PostgreSQL vs MySQL

### SQLite vs MySQL（重点）
- **核心类比**：SQLite 不是客户端-服务器数据库，而是一个**直接嵌入在当前进程内存里的本地单文件关系库**（相当于一个带 SQL 解析器、B+ 树和 ACID 事务日志的本地文件引擎）。
- **核心优势**：零网络开销、微秒级本机读取、天然“一书一个 `.sqlite` 文件”物理隔离与整文件备份。
- **4 个致命差异与避坑点**：
  1. **单写锁机制（无表/行并发写）**：即使开启 `WAL`（Write-Ahead Logging，读写可并发），同一时间全库**仍然只允许一个写事务**！
     - **铁律**：`BEGIN IMMEDIATE ... COMMIT` 写事务内**严禁调用 HTTP、LLM 接口、sleep 或耗时文件 IO**，否则写锁长时间不放，其他读写全部报 `SQLITE_BUSY`。
  2. **WAL 附属文件与覆盖恢复**：开启 WAL 后同目录会有 `-wal` 和 `-shm` 两个附属文件。
     - **最大坑**：绝对不能在数据库连接还开着的时候去删/覆盖 `.sqlite` 文件！Windows 会直接 `EBUSY/EPERM` 报错，macOS 会删掉目录入口但旧句柄继续写进“幽灵文件”导致静默丢数据。必须**先停写 -> `close()` -> 校验替换 -> 重开**，退出前执行 `PRAGMA wal_checkpoint(TRUNCATE)`。
  3. **有限的 DDL 修改**：SQLite 不支持直接 `ALTER TABLE` 修改列上的 `CHECK(...)` 约束或删除外键约束。一旦改枚举约束，必须「建新表 -> 导数据 -> 删旧表 -> 重命名」向前迁移。
  4. **中文全文检索（FTS5）**：SQLite 内置 FTS5 默认按空格分词，中文整句不空格搜不到；需要借助 `Intl.Segmenter` 先切词存入影子列。

### PostgreSQL vs MySQL（补充认知）
- 标准 SQL 大部分相通，但 PG 对事务/类型更严格：`DDL` 可纳入事务回滚、`JSONB`（二进制 JSON 支持 GIN 索引）远强于 MySQL、`pgvector` 插件让它能把结构化业务表和 AI 向量检索放在同一笔 ACID 事务里。

---

## 4. Electron 多进程桌面架构 & 本地通信 vs 微服务/Netty

| Electron 组件 | 架构角色类比 | 权限与能力边界 | 常见安全与稳定性坑 |
|---|---|---|---|
| **Main 主进程** | **API 网关 + 进程守护总控** | 拥有完整 OS 权限（文件系统、`safeStorage` 系统钥匙串加密、拉起子进程） | 不要把重计算放在主进程阻塞窗口事件；所有子进程（Core/Sidecar）必须管理好退出与崩溃拉起 |
| **Renderer 渲染进程** | **不可信的浏览器前端** | 只跑 Chromium 画面（HTML/CSS/JS）。按安全规范不能直接碰 Node.js 与文件系统 | **安全铁律**：不要直接传敏感路径或让渲染层直连本地任意端口/直接保管明文 API Key |
| **Preload 预加载脚本** | **唯一受控 BFF 代理白名单** | 通过 `contextBridge` 暴露严格白名单后的方法给渲染层，收窄攻击面 | **避坑**：白名单漏配通道或透传裸 Error 会把底层异常吞成普通字符串，前端画不出恢复按钮 |
| **UtilityProcess (Core)** | **本机独立微服务进程** | 单独的 Node 运行时，专职管 SQLite、网关、业务状态机，避免卡死桌面 UI | 启动后通过 `parentPort` 发 `ready` 握手，监听 `disconnect/shutdown` 优雅清理 WAL；注意 Windows 不发 `SIGTERM` |
| **Loopback HTTP + NDJSON** | **本机 `127.0.0.1` Netty 长连接分段推送** | 监听 `127.0.0.1` 随机端口 + `Bearer Token` 鉴权；流式接口返回一行一个 JSON（`application/x-ndjson`） | **避坑**：绝不能用 `localhost`（Windows 可能解析到 IPv6 `::1` 连不上）；必须校验 Token 与 `Content-Type: application/json`；不同进程（渲染层 vs AI Sidecar）必须**令牌分权** |

---

## 5. Python & AI Agent 工程（LLM Gateway / 流式 / MCP / Sidecar）

- **流式帧协议（`meta` / `step` / `delta` / `proposal` / `done` / `error`）**：
  - 类比 Netty 自定义私有协议帧，按同一轮 `turn_id`（类比 `traceId`）把“用了哪个模型 -> 调了什么工具 -> 逐字吐出的文本 -> 产生的修改建议卡 -> 最终 token/费用账单”串成一条完整链路。
  - **避坑**：头帧和尾帧各自 `Date.now()` 会对不上账；必须在一次请求的入口用 `randomUUID()` 生成唯一 `turn_id` 贯穿全帧。
- **LLM Gateway（模型网关）**：
  - 类比 Spring Cloud Gateway + Sentinel 熔断器：统一处理路由（不同任务走不同模型）、预算限流、错误码分类（`401/402` 余额/密钥错严禁自动切高价渠道，`429/超时` 允许熔断顺延）与真实费用记账。
  - **避坑**：记账时必须用实际命中的 `endpoint.model_id`，严禁写死兜底模型名导致账单失真。
- **MCP（Model Context Protocol）**：
  - 类比「专门给大模型读写的标准化内部 Feign/RPC 接口契约」：把能力声明成工具名 + Zod 参数 Schema + 简短描述，让模型通过标准 JSON 工具调用协议调后端。
  - **安全核心**：高权限旁路（如 Sidecar/插件）**绝对禁止直接修改用户核心数据**，写操作只能提“修改提案（Proposal）”进待审表，由作者确认后才走单一真相源事件流落盘。
- **Python 在 AI 生态里的位置**：
  - 核心优势在于丰富的数值、模型推理与脚本胶水生态（类型标注 `typing/Pydantic` 也只在运行期靠 Pydantic 校验，原生语法同样是动态弱约束）。做工程服务时最常见陷阱是阻塞异步事件循环（`asyncio` 里混用同步 `requests`/`time.sleep`）以及可变默认参数（`def f(x=[])`）。
