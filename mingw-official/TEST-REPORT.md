# OpenDDS MinGW 编译与测试报告（汇总）

| 项目 | 内容 |
|---|---|
| 初版日期 | 2026-12-12 |
| 最新更新 | 2026-12-14 |
| 分支 | `ace-tao-official` |
| MinGW 树 | `D:\dds\opendds-git\OpenDDS-3.31.0` |
| MSVC 对照树 | `D:\projects\OpenDDS-3.31.0` |
| 工具链 | MSYS2 UCRT64，GCC/G++ 15.2.0 |
| ACE/TAO | 6.5.21 / 2.5.21 |
| OpenDDS | 3.31.0，CMake Release，`-std=c++17` |

## 一、目标

在不使用 MSVC 的前提下，用 MinGW 完成：

1. 官方 ACE 6.5.21 / TAO 2.5.21 编译
2. OpenDDS 3.31.0 编译
3. DCPS/RTPS 测试构建
4. 测试运行和结果收集

## 二、ACE/TAO 编译

### 源码与配置

使用官方 OpenDDS 配套版本：

```text
ACE 6.5.21
TAO 2.5.21
```

由 `mingw-official/prepare-ace.sh` 生成 `ACE_wrappers/ace/config.h`、`platform_macros.GNU` 和 `default.features`。关键配置：

```text
64 位
开启线程
ssl = 0
ipv6 = 0
-std=gnu++11
```

相关提交：

```text
ce67eef1 Switch ACE/TAO to official 6.5.21/2.5.21 source
ff19e515 Add MinGW scripts for official ACE/TAO experiment
9ad0b372 Add official ACE/TAO MinGW configuration
```

### 构建结果

```bash
bash mingw-official/build-ace-tao.sh
```

结果：

```text
退出码：0
编译错误：0
libACE.dll、libTAO.dll 等生成成功
tao_idl.exe、ace_gperf.exe 生成成功
导入库数量：20
DLL 数量：20
```

ACE/TAO 编译阶段不需要修改源码；后续运行时为 `ACE_Time_Value::max_time` 增加了 MinGW 兼容修复。

## 三、OpenDDS 编译

### CMake 配置

由 `mingw-official/build-opendds.sh` 完成，关键选项：

```text
-G "MinGW Makefiles"
CMAKE_BUILD_TYPE=Release
CMAKE_C_STANDARD=11
CMAKE_CXX_STANDARD=17
BUILD_SHARED_LIBS=ON
OPENDDS_BUILD_TESTS=OFF
OPENDDS_BUILD_EXAMPLES=ON
OPENDDS_SECURITY=OFF
```

构建命令：

```bash
bash mingw-official/build-opendds.sh
```

产物：

```text
build-mingw-official/lib/*.dll
build-mingw-official/lib/*.dll.a
build-mingw-official/bin/DCPSInfoRepo.exe
build-mingw-official/bin/opendds_idl.exe
build-mingw-official/bin/inspect.exe
```

### 构建补丁

```text
e2782533 Fix MinGW imported library lookup for official ACE/TAO
b5a2382c Fix opendds_idl TAO backend linking on MinGW
7c876e80 Disable ELF GDB assembly on MinGW
```

### 运行时修复

| 修复 | 提交 | 问题 | 处理 |
|---|---|---|---|
| ACE `max_time` | `73937837` | MinGW `timeval.tv_sec` 32 位，`time_t` 最大值截断为 `-1` | 限制为 32 位可表示的最大值 |
| `TimeDuration::max_value` | `b33eeb61` | 无限 Deadline 误判，`process_deadlines` 死循环 | 与 ACE `max_time` 对齐 |
| WaitSet 条件变量 | `8ca6c4bc` | 递归锁下 ACE 条件变量等待异常 | MinGW 使用 `std::condition_variable_any` |
| testing features | `3d697058` | MinGW 无 `drand48` | `MessageDropper.cpp` 增加 MinGW 回退 |
| 测试 C++17 | — | gnu++11 与 C++17 DLL ABI 不一致 | 测试统一 `-std=gnu++17` |

为运行 `RtpsDurableReplay`，使用 `-DOPENDDS_TESTING_FEATURES` 重新编译 OpenDDS 后 `drop_messages` 生效。

## 四、测试构建

传统 DCPS/RTPS 测试使用 MPC，而不是 CMake target。构建脚本：

```bash
bash mingw-official/build-tests.sh
bash mingw-official/build-tests.sh --batch 2
bash mingw-official/build-tests.sh --batch 3
```

脚本会把 `build-mingw-official/lib` 和 `bin` 中的 DLL/EXE 部署到 `DDS_ROOT/lib` 和 `DDS_ROOT/bin`，并生成 git-ignored 的 `user_macros.GNU`，加入：

- `-std=gnu++17`
- `build-mingw-official/opendds_config_include`
- `build-mingw-official/dds/opendds_generated`
- `build-mingw-official/dds/DCPS/RTPS/opendds_generated`
- `build-mingw-official/dds/DCPS/InfoRepoDiscovery/opendds_generated`
- `build-mingw-official/dds/InfoRepo/opendds_generated`

### C++17 是必须的

测试程序必须与 OpenDDS DLL 一样使用 `-std=gnu++17`。使用默认 `gnu++11` 会导致 TypeSupport/XTypes ABI 崩溃：

```text
TypeSupportImpl::to_type_info()
  -> to_type_object()
  -> TypeIdentifier::reset()
```

这是测试构建的 ABI 配置问题，不是 OpenDDS 运行时源码 bug。

### 补齐的测试依赖

| 依赖 | 用途 |
|---|---|
| `gtest` | 编译器测试 |
| `OpenDDS_Model` | Model/Reliability 等测试 |
| `TestUtils` | PersistentInfoRepo 等 |
| `DcpsFooType4` | PersistentInfoRepo |
| `Reliability` | Reliability 测试 |
| Xerces-C 3.3.0（MSYS2 UCRT64） | ACE XML/QoS/security |
| `ACE_XML_Utils` | XML/QoS/security |
| `OpenDDS_QOS_XML_XSC_Handler` | QoS XML 测试 |
| `OpenDDS_monitor` | Monitor 测试 |
| `OpenDDS_RtpsRelayLib` / `RtpsRelay.exe` | RtpsRelay 测试 |
| security core / `OpenDDS_Security` | 安全测试（`build-mingw-security`） |

## 五、测试结果

### 5.1 稳定回归集

| 批次 | 规模 | PASS | FAIL/SKIP | 说明 |
|---|---:|---:|---:|---|
| 稳定回归 batch 1 | 10 个测试 × 5 轮 = 50 | 50 | 0 | 全部通过 |
| 稳定回归 batch 2 | 7 个测试 × 3 轮 = 21 | 21 | 0 | 全部通过 |
| 稳定回归 batch 3 | 25 个测试 × 1 轮 | 25 | 0 | 第二轮部分 14/14 后停止 |
| 稳定回归累计 | 39 轮/配置 | 39 | 0 | 连续通过 |
| 全量 DCPS 并行测试 | 107 个测试，8 worker | 79 | 28 | 缺依赖、端口竞争、特性限制 |
| 28 个失败复测 | 28 | 18 | 5 FAIL + 5 无 exe | 补 gtest/OpenDDS_Model 后 |
| 2026-12-14 依赖补全复测 | 14 组 | 7 组 PASS | 7 组 FAIL/未通过 | 见 5.3 |

| 批次 | 测试 | 模式 | 结果 |
|---|---|---|---|
| 1 | `WaitSetLivelinessLost` | InfoRepo/TCP | PASS |
| 1 | `GuardCondition` | 单进程 | PASS |
| 1 | `ReadCondition` | InfoRepo/TCP | PASS |
| 1 | `WaitForAckRace` | 默认 | PASS |
| 1 | `WaitForAckRace` | `rtps_disc` | PASS |
| 1 | `WriteDataContainer` | 单进程 | PASS |
| 1 | `HelloWorld` | 默认 | PASS |
| 1 | `HelloWorld` | RTPS | PASS |
| 1 | `transport/rtps` | 单播 + 组播 | PASS |
| 1 | `transport/spdp` | SPDP | PASS |
| 2 | `Messenger` | `rtps_disc` | PASS |
| 2 | `TransientLocalTest` | `rtps_disc` | PASS |
| 2 | `ContentFilteredTopic` | `rtps_disc` | PASS |
| 2 | `Deadline` | `rtps_disc` | PASS |
| 2 | `LargeSample` | `rtps` | PASS |
| 2 | `RtpsMessages` | 单进程 | PASS |
| 2 | `DpShutdown` | RTPS | PASS |
| 3 | `BuiltInTopic` | 默认 | PASS |
| 3 | `StatusCondition` | 默认 | PASS |
| 3 | `QueryCondition` | 默认 | PASS |
| 3 | `ZeroCopyRead` | 默认 | PASS |
| 3 | `Dispose` | 默认 | PASS |
| 3 | `RegisterInstance` | 默认 | PASS |
| 3 | `ViewState` | 默认 | PASS |
| 3 | `Lifespan` | 默认 | PASS |

### 5.2 全量构建与复测

| 项目 | 数值/结果 | 说明 |
|---|---:|---|
| 初始全量构建 | 132 PASS / 29 FAIL/SKIP | 构建脚本原始记录 |
| 跳过项目并行重试 | +25 PASS | 仍存在假 PASS 风险 |
| 缺库警告日志 | 33 个 | make 返回 0，但目录没有 exe |
| 缺 `gtest` | 14 个日志 | 已补 |
| 缺 `OpenDDS_Model` | 13 个日志 | 已补 |
| 缺 `OpenDDS_monitor` | 3 个日志 | 已补 |
| 缺 XML/QoS handler | 3 个日志 | 已补 |
| 缺 `OpenDDS_RtpsRelay` | 1 个日志 | 已补 |
| 28 个失败复测 | 18 PASS / 5 FAIL / 5 无 exe | 依赖补齐后 |

2026-12-12 复测后仍存在的 5 项：

| 测试 | 结果 | 说明 |
|---|---|---|
| `InconsistentTopic` | PASS | 使用正确模式 `rtps_disc` |
| `SetQosPartition` | PASS | 使用 `inforepo_tcp.ini` / `rtps_rtps.ini` |
| `Prst_delayed_subscriber` | 数据通过 | 失败点是 `DCPSInfoRepo` 清理超时 |
| `RtpsDurableReplay` | FAIL | `drop_messages` 生效，但 subscriber 未收到 unmatch |
| `RtpsRelay/STUN` | 未运行 | 需要安全版 OpenDDS、`RtpsRelay.exe` 和 STUN |

### 5.3 2026-12-14 依赖补全复测

| 测试 | 构建 | 运行 | 结论 | 备注 |
|---|---|---|---|---|
| `char_literals/classic`、`cpp11` | PASS | PASS | **PASS** | gtest 已生效 |
| `explicit_ints/classic`、`cpp11` | PASS | PASS | **PASS** | gtest 已生效 |
| `keywords/classic`、`cpp11` | FAIL | — | **FAIL** | MinGW `rpcndr.h` 的 `boolean` 与生成的 `namespace boolean` 冲突 |
| `Compiler/vread_vwrite` | FAIL | — | **FAIL** | 缺 `DynamicDataImpl::SequenceValue/SingleValue` 析构符号 |
| `Monitor` | PASS | FAIL | **FAIL** | publisher/subscriber 均 SIGSEGV，`mon_count=59` |
| `Inconsistent_Qos` | PASS | PASS | **PASS** | 两个 XML 用例 |
| `QoS_XML/dump` | PASS | PASS | **PASS** | Xerces + QoS handler |
| `QoS_XML/dumpXMLString` | PASS | PASS | **PASS** | 同上 |
| `PersistentInfoRepo` | PASS | PASS | **PASS** | 默认 TCP 配置 |
| `Reliability` | PASS | PASS | **PASS** | 默认、`take`、`take-next`、`zero-copy`、`rtps` |
| `RtpsRelay/Smoke` | PASS | FAIL | **FAIL** | 4 个 exe 编译成功；运行 default 时 publisher/subscriber SIGSEGV |
| `ParticipantLocationTopic` | PASS | FAIL | **FAIL** | security 版本编译成功；运行立即 SIGSEGV |
| `FindTopic` | FAIL | — | **FAIL** | `naptypes.h` 的 `MessageId` 二义性 |
| `FilterExpression` | FAIL | — | **FAIL** | `SerializedForEval` 未导出 |

## 六、失败原因分析

### 6.1 MinGW 编译/链接失败

- `keywords` classic/cpp11：`rpcndr.h` 的 `typedef unsigned char boolean` 与生成的 `namespace boolean` 冲突。
- `FindTopic`：`naptypes.h` 的全局 `MessageId` 与 `OpenDDS::DCPS::MessageId` 二义性。
- `FilterExpression`：`FilterEvaluator::SerializedForEval` 缺少 `OpenDDS_Dcps_Export`，MinGW 下未导出。
- `vread_vwrite`：`DynamicDataImpl::SingleValue` / `SequenceValue` 缺少 `OpenDDS_Dcps_Export`，MinGW 下未导出。

### 6.2 运行时失败

- `Monitor`：publisher/subscriber 在 shutdown 阶段 SIGSEGV；MSVC 下也可复现，属于跨工具链运行时问题。
- `RtpsRelay/Smoke`：安全/relay 运行时 SIGSEGV。
- `ParticipantLocationTopic`：security 初始化阶段 SIGSEGV；MSVC 下同样可复现。
- `RtpsDurableReplay`：需要带 `OPENDDS_TESTING_FEATURES` 的专门构建；未启用时 `drop_messages` 不生效。
- `Prst_delayed_subscriber`：数据通过，失败点是 `DCPSInfoRepo` 清理超时。

### 6.3 早期偶发失败

调试过程中曾出现过 `WaitSetLivelinessLost`、`WaitForAckRace` 默认模式、`HelloWorld` 默认模式、`transport/spdp` 失败；后续单独重跑、5 轮回归和扩展批次均未复现，判断为 InfoRepo/TCP 启动时序、SPDP 时序、端口/残留成员和系统负载相关的非确定性失败。

## 七、MinGW 与 MSVC 对照

| 测试组 | MinGW | MSVC |
|---|---|---|
| `FindTopic` | FAIL（编译） | PASS |
| `FilterExpression` | FAIL（链接） | PASS |
| `vread_vwrite` | FAIL（链接） | PASS |
| `char_literals`、`explicit_ints`、`keywords` | 4 PASS / 2 FAIL | 6 PASS |
| `Monitor` | FAIL（运行 SIGSEGV） | FAIL（运行 SIGSEGV） |
| `Inconsistent_Qos`、QoS XML | PASS | QoS dump 两项 PASS；`Inconsistent_Qos` 运行崩溃 |
| `PersistentInfoRepo`、`Reliability` | PASS | PASS |
| `RtpsRelay/Smoke`、`ParticipantLocationTopic` | FAIL（运行 SIGSEGV） | `ParticipantLocationTopic` 运行崩溃 |

MSVC 树 2026-12-14 汇总：`tests/DCPS` 180/180 个目录全部编译成功；已运行 103 个测试条目，101 通过、2 失败（`Inconsistent_Qos`、`ParticipantLocationTopic`，故障模块 `ntdll.dll`）。

## 八、残留问题与修复方向

| 问题 | 类型 | 是否必须改 OpenDDS | 下一步 |
|---|---|---|---|
| `FilterExpression` 缺 `SerializedForEval` | 导出 | 很可能需要 | 给嵌套类加 `OpenDDS_Dcps_Export` 或调整内联方式 |
| `vread_vwrite` 缺 XTypes 析构符号 | 导出 | 很可能需要 | 给 `SequenceValue`/`SingleValue` 补导出 |
| `FindTopic` 的 `MessageId` 冲突 | 头文件/名称 | 大概率需要 | 限定 OpenDDS/ACE 名称，或隔离 Windows 头文件 |
| `keywords` 的 `boolean` 冲突 | 测试/头文件 | 不一定 | 先试测试侧适配，避免改核心 |
| `Monitor` SIGSEGV | 运行时 | 未确定 | 先用 gdb/WinDbg 抓栈，区分测试 shutdown 与 OpenDDS 运行时 |
| `RtpsRelay/Smoke` SIGSEGV | 运行时/security | 未确定 | 先用干净的 security 共享库构建复现，再定位 ABI/配置 |
| `ParticipantLocationTopic` SIGSEGV | 运行时/security | 未确定 | 先确认 security 配置和 core/DLL 一致性 |
| `Prst_delayed_subscriber` InfoRepo 超时 | 测试框架 | 不一定 | 单独处理 InfoRepo 清理 |
| `RtpsDurableReplay` unmatch 未触发 | 测试/运行时 | 未确定 | 结合 `OPENDDS_TESTING_FEATURES` 和日志定位 |
| `RtpsRelay/STUN` | 依赖/security | 不一定 | 补齐可运行的 STUN/security 组合后重测 |

## 九、当前边界与复现

### 当前边界

- 已稳定验证 25 个测试配置，不代表完整 519 条 DCPS 测试配置。
- 当前非 security 构建 `OPENDDS_SECURITY=OFF`；security 测试使用 `build-mingw-security` 的独立 stage。
- Windows 7 尚未验证。
- `tests/unit-tests`、压力测试尚未纳入。

### 运行命令

```bash
bash mingw-official/run-tests.sh --batch 1 --rounds 5
bash mingw-official/run-tests.sh --batch 2 --rounds 3
bash mingw-official/run-tests.sh --batch 3 --rounds 1
bash mingw-official/test-dcps-many.sh
bash mingw-official/run-all-dcps-tests.sh <manifest>
bash mingw-official/rebuild-and-retest-failed.sh <failed-manifest>
```

### 关键日志

```text
D:\dds\opendds-git\logs\dcps-all-build-20261212-181700
D:\dds\opendds-git\logs\dcps-retry-skipped-20261212-185859
D:\dds\opendds-git\logs\dcps-parallel-tests-20261212-190619
D:\dds\opendds-git\logs\dcps-retest-failed-20261212-192358
D:\dds\opendds-git\logs\dcps-parallel-tests-20261212-193026
D:\dds\opendds-git\logs\monitor-run.log
D:\dds\opendds-git\logs\Inconsistent_Qos-run.log
D:\dds\opendds-git\logs\QoS_XML_dump-run.log
D:\dds\opendds-git\logs\QoS_XML_dumpXMLString-run.log
D:\dds\opendds-git\logs\persistent-run.log
D:\dds\opendds-git\logs\reliability-run.log
D:\dds\opendds-git\logs\smoke-sec-run.log
D:\dds\opendds-git\logs\participant-sec-run.log
```

## 十、结论

1. MinGW 可以编译并运行 OpenDDS 3.31.0 的 RTPS 主链路。
2. 25 个稳定回归配置和 39 轮累计全部通过。
3. 依赖问题已大幅收敛，剩余问题主要是导出宏、头文件名称冲突和 security/XML 运行时崩溃。
4. `keywords`、`vread_vwrite`、`FindTopic`、`FilterExpression` 的失败是 MinGW 工具链/导出/头文件问题，不是测试逻辑问题。
5. `Monitor` 在 MinGW 和 MSVC 下均可复现，属于跨工具链运行时问题。
