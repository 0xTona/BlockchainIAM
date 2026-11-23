# PLAN THIẾT KẾ MÔ HÌNH CẤP QUYỀN, THU HỒI QUYỀN VÀ GHI NHẬN LỊCH SỬ THAY ĐỔI QUYỀN TRUY CẬP TRONG QUẢN TRỊ KHO QUỸ DAO

> **Đề tài 5 – Nhiệm vụ 3:** _Thiết kế mô hình cấp quyền, thu hồi quyền và ghi nhận lịch sử thay đổi quyền truy cập._  
> **Bài toán On-chain Native được chọn:** **Hệ thống Quản trị Kho quỹ DAO (DAO Treasury IAM)** — kết hợp **Linear Voting DAO cơ bản** (`1 token = 1 vote` dùng `ERC20Votes` Snapshot, bất biến tự nhiên trước Sybil và chống Flash-Loan) với kiến trúc phân quyền công nghiệp tích hợp **OpenZeppelin `AccessManager` / `AccessManaged` v5.7** và **Safe Smart Account v1.5 (`OwnerManager`, `ModuleManager`, `GuardManager`, `ITransactionGuard`, `IModuleGuard`)**.  
> **Tiền đề nghiên cứu:** Kế thừa trực tiếp khung **IAAA** từ [`NghienCuu_QuanLyDanhTinh_KiemSoatTruyCap_TruyenThong.md`](./NghienCuu_QuanLyDanhTinh_KiemSoatTruyCap_TruyenThong.md) và mã nguồn chuẩn trong [`Tài liệu/BlockchainAccessControl/`](./Tài%20liệu/BlockchainAccessControl/README_TAI_LIEU.md) (`OpenZeppelin_AccessManager.sol`, `OpenZeppelin_AccessManaged.sol`, `Safe_Gnosis/Safe.sol`, `OwnerManager.sol`, `ModuleManager.sol`, `GuardManager.sol`, `Zodiac_Roles.sol`, `Zodiac_Membership.sol`, `ERC-1056_EthereumDIDRegistry.sol`).

---

## 1. TẠI SAO CHỌN BÀI TOÁN QUẢN TRỊ KHO QUỸ DAO (ON-CHAIN NATIVE IAM)?

Khác với bài toán chia sẻ tệp tin off-chain (nơi dữ liệu bí mật vẫn phải phụ thuộc vào tầng giải mã/KMS ngoài chuỗi để bảo vệ quyền đọc), **Quản trị Kho quỹ DAO** là bài toán **thuần on-chain (On-chain Native)**:

* **Tài sản nằm trực tiếp trên chuỗi (ETH / ERC-20 trong Safe Smart Account):** Không cần bên thứ ba hay máy chủ ngoài chuỗi để "giữ hộ" hay "nhả khóa". Smart Contract trực tiếp giữ tài sản và cưỡng chế toàn vẹn quyền **GHI / THỰC THI (Write-Integrity)** ở tầng đồng thuận.
* **Tách rạch ròi Biểu quyết DAO vs. Vận hành IAM:** Biểu quyết DAO (Linear Voting `1 token = 1 vote`) chỉ xử lý các quyết định chiến lược (bổ nhiệm vai trò, đặt ngân sách, đổi cấu hình bảo mật) vì tốn nhiều ngày; còn toàn bộ **vận hành kho quỹ hằng ngày** (giải ngân trong hạn mức, chờ Timelock, giám sát Guardian, đóng băng khẩn cấp) do **hệ thống IAM (OpenZeppelin `AccessManager` + `Safe` Modules & Guards)** điều phối.
* **Kết nối trọn vẹn cả 4 tầng IAAA không khiên cưỡng:**
  * **I + A1 (Identification & Authentication):** Địa chỉ ví mật mã (EOA ECDSA / Smart Account `ERC-1271`), hỗ trợ mở rộng gắn cổng điều kiện động `IEligibilityHook` (kết nối DID/VC kiểu EBSI hoặc chứng chỉ nhân sự khi triển khai thực tế).
  * **A2 (Authorization):** Bộ đôi **OpenZeppelin `AccessManager`/`AccessManaged`** (PAP + PDP theo `(target, bytes4 selector) -> uint64 roleId`) và **Safe v1.5** (`M-of-N` Multi-sig + `TreasuryPolicyModule` + `ITransactionGuard` & `IModuleGuard`).
  * **A3 (Accounting & Auditing):** Sự kiện chuẩn của OpenZeppelin & Safe kết hợp bộ sự kiện kiểm toán mở rộng có chỉ mục (`AuditTrailBase` — `LOG4`) và cam kết băm lý do (`bytes32 reasonHash`), tối ưu Gas với **0 `SSTORE`** cho nhật ký.

---

## 2. KIẾN TRÚC TỔNG THỂ: TÍCH HỢP LINEAR VOTING DAO + OPENZEPPELIN ACCESSMANAGER + SAFE v1.5

### 2.1. Sơ đồ Kiến trúc 4 Tầng Phòng vệ Chiều sâu (Defense-in-Depth)

```mermaid
flowchart TB
    subgraph L1["Tầng 1: Biểu quyết Tối cao — Linear Voting DAO (Governance)"]
        Token["GovernanceToken (OpenZeppelin ERC20Votes)\nChốt số dư theo Checkpoints tại snapshotBlock"]
        DAO["LinearVotingDAO\nBiểu quyết tuyến tính 1 token = 1 vote\n(Bất biến trước Sybil, chống Flash-Loan -> Chỉ gọi qua Timelock)"]
        Token -->|"getPastVotes(voter, snapshotBlock)"| DAO
    end

    subgraph L2["Tầng 2: Điều phối Chính sách IAM — OpenZeppelin AccessManager (A2: PAP + PDP)"]
        AM["DAOAccessManager (kế thừa OpenZeppelin AccessManager)\n- Mapping (target, bytes4 selector) -> uint64 roleId\n- Grant Delay + Execution Delay (Timelock) + Guardian Cancel\n- Mở rộng: validUntil (TTL), usesRemaining, roleEpoch O(1), Static/Dynamic SoD"]
        Hook["IEligibilityHook (Tùy chọn)\nKiểm tra điều kiện động / DID-VC"]
        Audit["AuditTrailBase (Tầng A3)\nStructured Indexed Events (LOG4)\n+ Salted reasonHash (0 SSTORE)"]
        AM --> Audit
        Hook -.->|"staticcall isEligible() (nếu gắn)"| AM
    end

    subgraph L3["Tầng 3: Cổng Vận hành Kho quỹ — AccessManaged + Safe Module (A2: PEP)"]
        Mod["TreasuryPolicyModule\n- Kế thừa OpenZeppelin AccessManaged (modifier restricted)\n- Bật làm Safe Module (Safe.enableModule)\n- Hạn mức định kỳ (Periodic Allowance) + Whitelist người nhận"]
    end

    subgraph L4["Tầng 4: Kho quỹ Safe Smart Account v1.5 & Guard Độc lập (Vault + Safety Invariants)"]
        Safe["Safe Smart Account (Safe.sol)\n- Giữ trực tiếp ETH / ERC-20\n- OwnerManager: Hội đồng Multi-sig M-of-N\n- ModuleManager: execTransactionFromModule()\n- GuardManager: setGuard() & setModuleGuard()"]
        Guard["TreasurySafetyGuard\n(ITransactionGuard + IModuleGuard)\n- Cấm DELEGATECALL từ Module\n- Cấm Module tự sửa cấu hình Safe\n- Hậu kiểm số dư sàn dự trữ (minReserveFloor)"]
        Safe <-->|"Pre-check & Post-check\ncho CẢ Multi-sig lẫn Module"| Guard
    end

    subgraph OffChain["Tầng Kiểm toán Ngoài chuỗi (A3)"]
        Indexer["Event Indexer & Audit Verifier\nLọc Indexed Events + Tái dựng Point-in-Time + Đối chiếu reasonHash"]
    end

    DAO -->|"DAO_EXECUTOR_ROLE\n(schedule -> execute sau Timelock)"| AM
    AM -->|"canCall(caller, target, selector)\n+ consumeScheduledOp()"| Mod
    Mod -->|"execTransactionFromModule(\nCALL only, no DELEGATECALL)"| Safe
    Audit -->|"Indexed Events (OZ + Safe + Ext)"| Indexer
    Safe -->|"Safe Audit Events"| Indexer
```

### 2.2. Thiết kế Tầng Linear Voting DAO Cơ bản

Để giữ tầng DAO tối giản, chuẩn xác về mặt toán học và tập trung tối đa vào thiết kế IAM, `LinearVotingDAO` tập trung đúng 4 cơ chế cốt lõi:

1. **Biểu quyết Tuyến tính (`1 token = 1 vote`, bất biến tự nhiên trước Sybil):**
   * Sức mạnh biểu quyết bằng đúng số lượng quyền bầu `w = governanceToken.getPastVotes(voter, proposal.snapshotBlock)`. Việc chia $100$ token sang $100$ ví khác nhau vẫn cho tổng $100 \times 1 = 100$ phiếu — **không cần dựng thêm tầng chống Sybil/KYC bắt buộc** như Quadratic Voting.
2. **Chống Flash-Loan Voting bằng Snapshot (`OpenZeppelin ERC20Votes` / `Checkpoints`):**
   * Quyền biểu quyết được chốt cố định tại `proposal.snapshotBlock` (block trước khi mở bỏ phiếu) thông qua cơ chế `Checkpoints` của `ERC20Votes`, khiến việc vay nóng hoặc chuyển token trong lúc bỏ phiếu không tạo ra thêm phiếu nào.
3. **Phạm vi Đề xuất Giới hạn Rõ ràng:**
   * Đề xuất thắng (`forVotes > againstVotes` và đạt `quorum`) **không rút tiền trực tiếp từ Safe**, mà chỉ gọi `DAOAccessManager.schedule(...)` dưới vai trò `DAO_EXECUTOR_ROLE` để:
     * Cấp/thu hồi vai trò cấp cao (`TREASURY_MANAGER_ROLE`, `GUARDIAN_ROLE`, `SPENDER_ROLE`).
     * Thay đổi hạn mức chi tiêu chu kỳ / trần dự trữ / danh sách whitelist.
     * Phê duyệt khoản giải ngân quy mô lớn vượt thẩm quyền vận hành hằng ngày.
4. **Cửa sổ An toàn Timelock + Guardian:**
   * Mọi quyết định từ `LinearVotingDAO` đều chịu `executionDelay` (VD: 48 giờ) trên `DAOAccessManager`. Nếu phát hiện lỗ hổng governance hoặc thao túng đa số token, **`GUARDIAN_ROLE`** (hoặc Safe Multi-sig) có quyền gọi `cancel()` trước khi giao dịch được thực thi.

---

## 3. PHÂN TÍCH SÂU KIẾN TRÚC IAM (OPENZEPPELIN ACCESSMANAGER + SAFE v1.5)

### 3.1. Ma trận Vai trò & Nguyên tắc Phân tách Trách nhiệm (RBAC + SoD)

Hệ thống sử dụng định danh vai trò `uint64` chuẩn của `OpenZeppelin_AccessManager.sol` (`ADMIN_ROLE = 0`, `PUBLIC_ROLE = type(uint64).max`):

| `roleId` | Tên Vai trò | Chủ thể nắm giữ điển hình | Quyền hạn chính (Selector-scoped) | Độ trễ mặc định (`Grant` / `Exec`) | Xung đột Tĩnh (`Static SoD`) |
| :---: | :--- | :--- | :--- | :---: | :--- |
| `0` | **`ADMIN_ROLE`** | **Safe Multi-sig ($M$-of-$N$)** | Quản trị cấu trúc vai trò, gán `(target, selector) -> roleId`, cấu hình SoD, `setTargetAdminDelay`, chuyển `authority` | `24h` / `48h` (với mục tiêu trọng yếu) | Tách biệt quản trị bằng Multi-sig $M$-of-$N$ |
| `1` | **`DAO_EXECUTOR_ROLE`** | Hợp đồng `LinearVotingDAO` | Thực thi đề xuất đã thắng biểu quyết DAO (cấp vai trò quản lý, chỉnh ngân sách, giải ngân tầng lớn) | `0` (gán lúc deploy) / `48h` (Timelock) | Chỉ là contract `LinearVotingDAO` |
| `2` | **`TREASURY_MANAGER_ROLE`** | Trưởng ban Tài chính DAO | Cấu hình hạn mức chu kỳ (`setAllowance`), thêm/xóa địa chỉ whitelist nhận tiền trong trần DAO | `24h` / `12h` | **Xung đột cứng với `GUARDIAN_ROLE`** |
| `3` | **`SPENDER_ROLE`** | Kế toán / Operator vận hành | Giải ngân hằng ngày trong hạn mức định kỳ (`disburseETH`, `disburseERC20`); giao dịch có `executionDelay > 0` tự đi qua Timelock (`schedule -> execute`) của OpenZeppelin `AccessManager` | `12h` / `0` (hoặc Timelock nếu cấu hình) | **Xung đột cứng với `GUARDIAN_ROLE`** |
| `4` | **`GUARDIAN_ROLE`** | Hội đồng Bảo mật (Security Council) | `cancel()` lệnh chờ Timelock, `setTargetClosed()` (Circuit Breaker), `revokeRole()` & `bumpRoleEpoch()` khẩn cấp, bật `emergencyFreeze` trên Guard | `0` / `0` (**Phản ứng tức thì**) | **Xung đột cứng với `SPENDER_ROLE` & `TREASURY_MANAGER_ROLE`** (chỉ có quyền phòng thủ, **không được tự cấp quyền hay rút tiền**) |
| `2^64-1` | **`PUBLIC_ROLE`** | Mọi địa chỉ | Nạp tiền vào kho quỹ, gọi hàm `view` kiểm tra trạng thái & kiểm toán | `0` / `0` | Không |

### 3.2. Đặc tả Mô hình Dữ liệu Lai (OpenZeppelin `Access` + Extension Slot nén 128-bit)

Thay vì viết lại từ đầu và mất tính tương thích chuẩn công nghiệp, **`DAOAccessManager`** kế thừa trực tiếp `OpenZeppelin_AccessManager.sol` và gắn thêm bảng thuộc tính mở rộng **`RoleGrantExt`** (nén gọn trong nửa slot EVM — **128 bit**, học từ `Zodiac_Membership.sol`) + **`RolePolicyExt`**:

```text
1. OpenZeppelin Access Struct (Slot gốc của OZ AccessManager — 1 slot 256-bit):
   ┌──────────────────┬──────────────────────────────────────────────────────┐
   │  since (uint48)  │   delay (Time.Delay: current + pending + effect)     │
   └──────────────────┴──────────────────────────────────────────────────────┘
   -> Quản lý Grant Delay (validFrom = since) và Execution Delay (Timelock) chuẩn OZ.

2. RoleGrantExt Struct (Bổ sung — nén gọn 128 bits / 1 slot, chỉ 1 SLOAD bổ sung):
   ┌──────────────┬───────────────┬────────────┬────────┬───────┬──────────────┐
   │  validUntil  │ usesRemaining │ grantEpoch │ status │ flags │   reserved   │
   │   48 bits    │    32 bits    │  32 bits   │ 8 bits │ 8 bit │   128 bits   │
   └──────────────┴───────────────┴────────────┴────────┴───────┴──────────────┘
   - validUntil:    0 = không thời hạn; >0 = tự hết hạn khi block.timestamp >= validUntil
   - usesRemaining: type(uint32).max = không giới hạn; >0 = trừ nguyên tử sau mỗi lần gọi
   - grantEpoch:    so khớp với rolePolicyExt[roleId].currentEpoch (khởi tạo = 1)
   - status:        0=NONE, 1=ACTIVE, 2=SUSPENDED, 3=REVOKED, 4=CONSUMED
   - flags:         bit 0 = IS_BREAK_GLASS (quyền ứng cứu 1 lần, TTL ngắn)
```

Cấu trúc **Hạn mức Chi tiêu Định kỳ (`PeriodicAllowance`)** trên `TreasuryPolicyModule` (học trực tiếp từ cơ chế `Allowances / Consumption` của `Zodiac_Roles.sol`):

```solidity
struct PeriodicAllowance {
    uint128 maxPerPeriod;   // Trần chi tiêu tối đa trong 1 chu kỳ (VD: 10 ETH / 7 ngày)
    uint128 spentInPeriod;  // Đã giải ngân trong chu kỳ hiện tại
    uint48  periodSeconds;  // Độ dài chu kỳ (VD: 7 days)
    uint48  periodStart;    // Mốc bắt đầu chu kỳ hiện tại (tự reset khi now >= periodStart + periodSeconds)
    uint128 maxSingleTx;    // Trần tối đa cho 1 giao dịch đơn lẻ
}
```

### 3.3. Cơ chế Tích hợp Kép với Safe Smart Account v1.5 (`ITransactionGuard` + `IModuleGuard`)

Đây là điểm nhấn kỹ thuật quan trọng nhất khi tích hợp **Safe v1.5** (`Safe_Gnosis/ModuleManager.sol` & `GuardManager.sol`):

* **Cảnh báo bảo mật gốc trong `Safe_Gnosis/ModuleManager.sol` (dòng 61–63):** Một Safe Module được bật qua `enableModule()` có thể gọi `execTransactionFromModule()` mà **bỏ qua ngưỡng đa chữ ký $M$-of-$N$** của `Safe.execTransaction()`.
* **Giải pháp Khóa Kép trong Thiết kế:**
  1. **`TreasuryPolicyModule`** là Module **duy nhất** được bật trên Safe, kế thừa `OpenZeppelin AccessManaged` (mọi hàm ghi đều gắn modifier **`restricted`** bắt buộc hỏi `DAOAccessManager`).
  2. **`TreasurySafetyGuard`** kế thừa đồng thời cả **`BaseTransactionGuard` (`ITransactionGuard`, interface `0xe6d7a83a`)** lẫn **`BaseModuleGuard` (`IModuleGuard`, interface `0x58401ed8`)**, được cài vào Safe qua `Safe.setGuard(guard)` và `Safe.setModuleGuard(guard)`.
  3. **Bốn Luật Bất biến Cứng tại `TreasurySafetyGuard` (không thể bị Module vượt qua ngay cả khi `TreasuryPolicyModule` có bug):**
     * **Luật 1 (No Module DelegateCall):** Trong `checkModuleTransaction()`, nếu `operation == Enum.Operation.DelegateCall` $\rightarrow$ **`revert ModuleDelegateCallForbidden()`**.
     * **Luật 2 (No Module Self-Mutation):** Trong `checkModuleTransaction()`, nếu `to == address(safe)` $\rightarrow$ **`revert ModuleCannotMutateSafe()`** (cấm tuyệt đối Module tự gọi `addOwnerWithThreshold`, `changeThreshold`, `enableModule`, `setGuard`, hay `setModuleGuard`!).
     * **Luật 3 (Emergency Freeze & Hard Cap):** Nếu `emergencyFrozen == true` (do `GUARDIAN_ROLE` bật) hoặc `value > hardSingleTxCap` $\rightarrow$ **`revert GuardBlocked()`**.
     * **Luật 4 (Post-Execution Reserve Floor):** Trong `checkAfterModuleExecution()` (và `checkAfterExecution()` trừ chế độ khẩn cấp Multi-sig), kiểm tra `address(safe).balance >= minEthReserve` (và số dư stablecoin dự trữ $\ge$ `minTokenReserve`). Nếu thấp hơn sàn $\rightarrow$ **`revert ReserveFloorBreached()`**, hoàn tác toàn bộ giao dịch nguyên tử!

---

## 4. THIẾT KẾ CHI TIẾT MÔ HÌNH CẤP QUYỀN (GRANTING MODEL)

### 4.1. Máy Trạng thái Vòng đời Quyền

```mermaid
stateDiagram-v2
    [*] --> NONE
    NONE --> PENDING_ACTIVE : grantRoleWithPolicy() co grantDelay > 0 (now < since)
    NONE --> ACTIVE : grantRoleWithPolicy() khong do tre (now >= since)
    PENDING_ACTIVE --> ACTIVE : Tu dong khi block.timestamp >= since (0 Gas)
    PENDING_ACTIVE --> REVOKED : revokeRole() / bumpRoleEpoch() (Guardian chan som)
    ACTIVE --> SUSPENDED : suspendRole() (Tam khoa khi nghi ngo bat thuong)
    SUSPENDED --> ACTIVE : unsuspendRole() (Kiem tra lai SoD + Epoch + TTL)
    SUSPENDED --> REVOKED : revokeRole() / renounceRole() / bumpRoleEpoch()
    ACTIVE --> EXPIRED : Tu dong khi block.timestamp >= validUntil (0 Gas)
    ACTIVE --> CONSUMED : Tu dong khi usesRemaining ve 0 (Atomic)
    ACTIVE --> REVOKED : revokeRole() / renounceRole() / bumpRoleEpoch() (Tuc thi)
    EXPIRED --> ACTIVE : Cap moi (Qua lai du tien kiem & grantDelay)
    CONSUMED --> ACTIVE : Cap moi
    REVOKED --> ACTIVE : Cap moi
```

### 4.2. Các Cơ chế Cấp quyền Được Hỗ trợ

1. **Cấp quyền Chuẩn kèm Độ trễ & Ngữ cảnh (`grantRoleWithPolicy`):**
   * Kế thừa `AccessManager.grantRole(roleId, account, executionDelay)` và mở rộng thêm `(validUntil, usesRemaining, reasonHash)`.
   * **Tiền kiểm bắt buộc:**
     1. Người gọi giữ `getRoleAdmin(roleId)` đang hiệu lực (và đã qua `executionDelay` nếu vai trò quản trị đó yêu cầu Timelock).
     2. `account != address(0)` và `roleId != PUBLIC_ROLE`.
     3. **Static SoD Check:** Kiểm tra `account` **không** đang giữ bất kỳ vai trò xung đột $r' \in \mathcal{C}(roleId)$ nào ở trạng thái `ACTIVE` hoặc `PENDING_ACTIVE` (chặn cấp song song 2 vai trò xung đột trong cửa sổ `grantDelay`!).
     4. **Quy tắc `ADMIN_ROLE`:** Bắt buộc `validUntil == 0` và `usesRemaining == type(uint32).max` (chống tự khóa quản trị do hết hạn).
     5. **Kiểm tra thời hạn:** Nếu `validUntil != 0`, yêu cầu `validUntil >= effectiveSince + MIN_GRANT_DURATION` ($\ge 300\text{s}$, chống lệ thuộc sai số timestamp $\pm 12\text{s}$ của validator).
     6. **Grant Delay chuẩn OpenZeppelin:** Thành viên mới nhận `since = block.timestamp + getRoleGrantDelay(roleId)`. Trong cửa sổ `grantDelay`, quyền chưa thể dùng để `GUARDIAN_ROLE` kịp giám sát & hủy nếu bất thường.
2. **Cấp quyền Qua Biểu quyết DAO (`LinearVotingDAO -> DAOAccessManager`):**
   * Cộng đồng tạo đề xuất cấp `TREASURY_MANAGER_ROLE` hoặc `SPENDER_ROLE` $\rightarrow$ chủ sở hữu `ERC20Votes` bỏ phiếu tuyến tính `1 token = 1 vote` theo số dư tại `snapshotBlock` $\rightarrow$ thắng phiếu $\rightarrow$ `LinearVotingDAO` gọi `DAOAccessManager.schedule(...)` (chờ Timelock 48h) $\rightarrow$ hết Timelock gọi `execute(...)` cấp quyền.
3. **Cấp quyền Ứng cứu Khẩn cấp (`grantBreakGlassRole` — BGAC):**
   * Áp dụng cho tình huống khẩn cấp (VD: cần di chuyển tài sản sang ví cứu hộ khi phát hiện lỗ hổng bên ngoài), kích hoạt bởi Safe Multi-sig `ADMIN_ROLE`:
   * Ràng buộc cứng: `validUntil <= block.timestamp + 1 hours`, `usesRemaining == 1`, `reasonHash != bytes32(0)`, gắn `FLAG_BREAK_GLASS` và phát cảnh báo `BreakGlassActivated`.
4. **Phân quyền ở Tầng Chủ sở hữu Safe (`Safe.OwnerManager`):**
   * Việc thêm/xóa/hoán đổi chủ sở hữu Hội đồng Safe (`addOwnerWithThreshold`, `removeOwner`, `swapOwner`, `changeThreshold`) chạy qua danh sách liên kết $O(1)$ của `OwnerManager.sol` kèm ngưỡng phê duyệt $M$-of-$N$ (luôn kiểm tra `threshold >= 1 && threshold <= ownerCount` — lỗi `GS201`/`GS202`).

### 4.3. Luồng Tuần tự: Từ Biểu quyết DAO $\rightarrow$ Cấp quyền $\rightarrow$ Giải ngân Qua Safe & Guard

```mermaid
sequenceDiagram
    autonumber
    actor Voter as Cử tri (giữ ERC20Votes)
    participant DAO as LinearVotingDAO
    participant AM as DAOAccessManager (OZ)
    actor Guard as GUARDIAN_ROLE
    actor Spender as SPENDER_ROLE
    participant Mod as TreasuryPolicyModule (AccessManaged)
    participant Safe as Safe Smart Account v1.5
    participant SGuard as TreasurySafetyGuard (IModuleGuard)

    Note over Voter,DAO: Pha 1 — Biểu quyết Linear Voting (1 token = 1 vote) cấp SPENDER_ROLE (TTL 30 ngày)
    Voter->>DAO: castVote(proposalId, support) [getPastVotes(voter, snapshotBlock)]
    DAO->>AM: schedule(AM, grantRoleWithPolicy(SPENDER, bob, 30d, ...), now+48h)
    Note over Guard,AM: Cửa sổ Timelock 48h — GUARDIAN có quyền cancel() nếu bất thường
    DAO->>AM: execute(...) -> cấp SPENDER_ROLE (kèm Grant Delay 12h) & emit Audit

    Note over Spender,SGuard: Pha 2 — Vận hành Giải ngân Hằng ngày (100% On-chain Enforcement)
    Spender->>Mod: disburseETH(recipient, 2 ether, reasonHash)
    Mod->>AM: restricted -> canCall(bob, Mod, disburseETH.selector) + check TTL/Epoch/SoD
    AM-->>Mod: immediate = true (hoặc tiêu thụ ScheduledOp & giảm usesRemaining)
    Mod->>Mod: Kiểm tra Whitelist + Trừ PeriodicAllowance (CEI + nonReentrant)
    Mod->>Safe: execTransactionFromModule(recipient, 2 ether, "", CALL)
    Safe->>SGuard: checkModuleTransaction(recipient, 2 ether, "", CALL, Mod)
    Note over SGuard: Cấm DELEGATECALL, cấm to==Safe, kiểm hardCap & !emergencyFrozen
    Safe->>Safe: Chuyển 2 ETH trực tiếp tới recipient
    Safe->>SGuard: checkAfterModuleExecution(guardHash, true)
    Note over SGuard: Hậu kiểm số dư Safe >= minEthReserve (sai -> revert nguyên tử!)
    Safe-->>Mod: success = true + emit ExecutionFromModuleSuccess
```

---

## 5. THIẾT KẾ CHI TIẾT MÔ HÌNH THU HỒI QUYỀN (REVOCATION MODEL)

Áp dụng **Nguyên tắc Bất đối xứng Bảo mật:** *Cấp quyền có độ trễ (`Grant Delay`) và đồng thuận (`DAO` / `Multi-sig`), nhưng **Thu hồi quyền phải tức thì (Immediate Finality), không độ trễ và có độ phức tạp $O(1)$**.*

### 5.1. Bảy Cơ chế Thu hồi Đa tầng (Bao phủ từ Cấp Vai trò đến Cấp Kho quỹ Safe)

| # | Cơ chế Thu hồi | Tầng tác động | Chủ thể kích hoạt | Chi phí Gas | Thời điểm hiệu lực |
| :---: | :--- | :--- | :--- | :---: | :--- |
| **1** | **Thu hồi Chủ động Tức thì (`revokeRole`)** | `DAOAccessManager` | `roleAdmin`, `GUARDIAN_ROLE`, `ADMIN_ROLE` | $O(1)$ | Tức thì tại block xác nhận |
| **2** | **Tự Từ bỏ Quyền (`renounceRole`)** | `DAOAccessManager` | Chính tài khoản (`callerConfirmation == msg.sender`) | $O(1)$ | Tức thì (tự hủy khi lộ khóa cá nhân) |
| **3** | **Thu hồi Thụ động Tự động (TTL & Quota)** | `DAOAccessManager` | Tự động khi `now >= validUntil` hoặc `usesRemaining == 0` | **0 Gas** (TTL) | Chính xác tại mốc hết hạn / sau lượt cuối |
| **4** | **Thu hồi Động theo Điều kiện (`IEligibilityHook` — tùy chọn)** | Hợp đồng Hook (kiểu Hats / DID-VC) $\rightarrow$ `DAOAccessManager` | Khi trạng thái điều kiện của tài khoản thay đổi sang không hợp lệ | Chỉ phí `staticcall` | Tức thì vô hiệu hóa vai trò gắn hook mà không cần giao dịch thu hồi thủ công |
| **5** | **Thu hồi Hàng loạt $O(1)$ (`bumpRoleEpoch`)** | `DAOAccessManager` | `ADMIN_ROLE` hoặc `GUARDIAN_ROLE` | **$O(1)$** (1 `SSTORE`) | Tức thì vô hiệu hóa toàn bộ thành viên hiện tại của 1 vai trò (không bị Gas DoS dù có 10.000 user) |
| **6** | **Ngắt mạch & Hủy lệnh Timelock (`setTargetClosed`, `suspendRole`, `cancel`)** | `DAOAccessManager` + `TreasurySafetyGuard` | `GUARDIAN_ROLE` / `ADMIN_ROLE` | $O(1)$ | Tức thì đóng băng `TreasuryPolicyModule` hoặc bật `emergencyFreeze` tại `TreasurySafetyGuard` |
| **7** | **Thu hồi Cấp Tài khoản Kho quỹ (`disableModule`, `removeOwner`)** | **Safe Smart Account** | Safe Multi-sig ($M$-of-$N$) | $O(1)$ | Tức thì cắt hoàn toàn quyền truy cập kho quỹ của Module bị lỗi hoặc chủ sở hữu rời hội đồng |

### 5.2. Xử lý 4 Tình huống Biên Bảo mật Nghiêm trọng (Edge-Case Hardening)

1. **Chống Khóa Quản trị viên Cuối cùng (`LastAdminLockout`):**
   * Kế thừa và khắc phục cảnh báo trong `OpenZeppelin_AccessControl.sol` / `AccessManager.sol`: duy trì `EnumerableSet.AddressSet _admins` cho `ADMIN_ROLE`.
   * Mọi lệnh `revokeRole(ADMIN_ROLE, x)`, `renounceRole(ADMIN_ROLE, x)`, `suspendRole(ADMIN_ROLE, x)` hoặc `bumpRoleEpoch(ADMIN_ROLE)` phải chứng minh `_hasAnotherActiveAdmin(x) == true`, nếu không $\rightarrow$ **`revert LastAdminLockout()`**.
   * Ở tầng Safe, `OwnerManager.removeOwner()` đã tự bảo vệ `ownerCount >= threshold && threshold >= 1` (`GS201`/`GS202`).
2. **Chống Lỗ hổng TOCTOU trên Hàng đợi Timelock (`schedule -> revoke -> execute`):**
   * Khi `schedule()` một lệnh nhạy cảm, `operationId = keccak256(abi.encode(caller, target, data))` (khóa chặt selector và toàn bộ tham số, hết hạn sau `expiration = 1 weeks` theo `OpenZeppelin_AccessManager.sol`).
   * Tại thời điểm `execute()` hoặc `consumeScheduledOp()`, hệ thống **chạy lại toàn bộ bước kiểm tra quyền hiện hành** (`hasRole` + `validUntil` + `grantEpoch == currentEpoch` + `EligibilityHook` + `!targetClosed` + `Dynamic SoD`). Tài khoản đã bị thu hồi ở giữa chừng $\rightarrow$ **`revert` ngay lập tức**, dù lệnh đã được `schedule()` trước đó!
3. **Khởi tạo `currentEpoch = 1` & Chống Hồi sinh Quyền:**
   * Mọi vai trò hợp lệ đều có `currentEpoch >= 1` (slot mặc định `grantEpoch == 0` không bao giờ khớp). Tăng `currentEpoch += 1` dùng phép cộng kiểm tra tràn mặc định của Solidity `^0.8.24` (không dùng `unchecked`).
4. **Kiểm tra lại SoD khi Hồi phục (`unsuspendRole`) & Chống SoD Hồi tố:**
   * `unsuspendRole()` bắt buộc kiểm tra lại `grantEpoch`, `validUntil` và **Static SoD** (ngăn mở khóa lại vai trò xung đột với vai trò người dùng mới nhận trong lúc bị tạm khóa).
   * Đồng thời hàm kiểm tra quyền (`canCall` / `hasActiveRole`) thực thi **Dynamic SoD** trên danh sách xung đột giới hạn ($\le 8$ cặp/vai trò), đảm bảo bất biến SoD giữ vững ngay cả khi luật xung đột mới được thêm hồi tố!

---

## 6. CƠ CHẾ KIỂM TRA QUYỀN TRƯỚC THAO TÁC (PEP / PDP — CẦU NỐI SANG NHIỆM VỤ 4)

### 6.1. Đường ống Đánh giá 8 Bước Kết hợp OpenZeppelin `restricted` + Safe `IModuleGuard`

```mermaid
flowchart TD
    Start(["Caller gọi hàm trên TreasuryPolicyModule\nmodifier restricted (OpenZeppelin AccessManaged)"]) --> S1

    S1{"Bước 1: Circuit Breaker\n!isTargetClosed(target) && !roleFrozen?"}
    S1 -- "False" --> R1["Revert: TargetOrRoleClosed()"]
    S1 -- "True" --> S2

    S2["Bước 2: Selector-to-Role Resolution (OZ)\nroleId = getTargetFunctionRole(target, bytes4(msg.data[0:4]))"] --> S3

    S3{"Bước 3: Membership, Status & Epoch\nstatus == ACTIVE && grantEpoch == role.currentEpoch?"}
    S3 -- "False" --> R3["Revert: UnauthorizedOrRevoked()"]
    S3 -- "True" --> S4

    S4{"Bước 4: Temporal Context (Grant Delay & TTL)\nsince <= block.timestamp &&\n(validUntil == 0 || block.timestamp < validUntil)?"}
    S4 -- "False" --> R4["Revert: RoleNotYetActive / RoleExpired"]
    S4 -- "True" --> S5

    S5{"Bước 5: Quota, Dynamic SoD & Eligibility Hook\nusesRemaining > 0 && !hasActiveSoDConflict() &&\n(hook == 0 || hook.isEligible(caller, roleId))?"}
    S5 -- "False" --> R5["Revert: Quota / SoD / Ineligible"]
    S5 -- "True" --> S6

    S6{"Bước 6: Timelock Check (OZ Execution Delay)\ndelay == 0 hoặc đã schedule đủ thời gian & chưa hết hạn?"}
    S6 -- "False" --> R6["Revert: ScheduleRequired / NotReady / Expired"]
    S6 -- "True" --> S7

    S7["Bước 7: Atomic Effects (CEI + nonReentrant)\n- Tiêu thụ ScheduledOp (nếu delay > 0)\n- Giảm usesRemaining (nếu hữu hạn; về 0 -> CONSUMED)\n- Kiểm tra Whitelist & trừ PeriodicAllowance"] --> S8

    S8["Bước 8: Safe Execution + IModuleGuard\nSafe.execTransactionFromModule(to, value, data, CALL)\n-> checkModuleTransaction() [cấm DELEGATECALL, to!=Safe, cap]\n-> Thực thi chuyển tài sản\n-> checkAfterModuleExecution() [hậu kiểm minReserveFloor]\n-> emit Audit Events"] --> Done(["Hoàn tất giao dịch nguyên tử"])
```

### 6.2. Phòng ngừa Các Lỗ hổng Kinh điển (ACFIX & OpenZeppelin / Safe Warnings)

1. **Cảnh báo `Multicall` + `delegatecall` từ `OpenZeppelin_AccessManager.sol` (dòng 63–65):** `TreasuryPolicyModule` **không** kế thừa `Multicall` dùng `delegatecall` để tránh lách kiểm tra `selector` hoặc chạm vào `setAuthority(address)`.
2. **Cảnh báo `restricted` từ `OpenZeppelin_AccessManaged.sol` (dòng 37–53):** Modifier `restricted` **chỉ gắn lên hàm `external`**, tuyệt đối không gắn lên hàm `internal`, `receive()` hoặc `fallback()`.
3. **Chặn `tx.origin` & Reentrancy:** Chỉ dùng `_msgSender()`, bảo vệ mọi hàm giải ngân bằng `nonReentrant` và trừ `usesRemaining` + `spentInPeriod` **trước** khi gọi `Safe.execTransactionFromModule()` (**CEI Pattern**).
4. **Cảnh báo `Safe.ModuleManager.sol` (dòng 61–63):** Bắt buộc gắn `TreasurySafetyGuard` qua `setModuleGuard()` để Module không bao giờ có toàn quyền vô hạn lên Safe.

---

## 7. MÔ HÌNH GHI NHẬN LỊCH SỬ THAY ĐỔI QUYỀN TRUY CẬP (EVENT-BASED IMMUTABLE AUDIT — TẦNG A3)

### 7.1. Kiến trúc Kiểm toán Dựa trên Sự kiện (Structured Indexed Events)

Thay vì lưu mảng `AuditEntry[]` hay duy trì biến trạng thái kiểm toán on-chain gây tốn Gas `SSTORE`, hệ thống tận dụng trực tiếp **EVM Event Logs** bất biến (được bảo vệ bởi Merkle Receipt Trie trong mỗi block) kết hợp **2 lớp đồng bộ**:

1. **Lớp 1 — Sự kiện Chuẩn Công nghiệp + Sự kiện Mở rộng (`Structured Indexed Events`, $\le 3$ `indexed` params / `LOG4`, 0 `SSTORE`):**
   * **Tái sử dụng trọn vẹn bộ sự kiện chuẩn của OpenZeppelin `IAccessManager`:** `RoleGranted`, `RoleRevoked`, `RoleAdminChanged`, `RoleGuardianChanged`, `RoleGrantDelayChanged`, `TargetFunctionRoleUpdated`, `TargetClosed`, `OperationScheduled`, `OperationExecuted`, `OperationCanceled`.
   * **Tái sử dụng trọn vẹn bộ sự kiện chuẩn của Safe v1.5:** `AddedOwner`, `RemovedOwner`, `ChangedThreshold`, `EnabledModule`, `DisabledModule`, `ChangedGuard`, `ChangedModuleGuard`, `ExecutionSuccess`, `ExecutionFromModuleSuccess`.
   * **Bổ sung sự kiện mở rộng (`AuditTrailBase`) cho ngữ cảnh IAM & Kho quỹ:**

```solidity
event RolePolicyGranted(
    uint64  indexed roleId,
    address indexed account,
    address indexed actor,
    uint48  validFrom,
    uint48  validUntil,
    uint32  usesRemaining,
    uint32  executionDelay,
    uint32  grantEpoch,
    bytes32 reasonHash
);

event RolePolicyRevoked(
    uint64  indexed roleId,
    address indexed account,
    address indexed actor,
    uint8   revokeType,       // 1=EXPLICIT, 2=RENOUNCED, 3=SUSPENDED, 4=CONSUMED
    bytes32 reasonHash
);

event RolePolicyUnsuspended(
    uint64  indexed roleId,
    address indexed account,
    address indexed actor,
    bytes32 reasonHash
);

event RoleEpochBumped(
    uint64  indexed roleId,
    address indexed actor,
    uint32  newEpoch,
    bytes32 reasonHash
);

event SoDPolicyUpdated(
    uint64  indexed roleA,
    uint64  indexed roleB,
    address indexed actor,
    bool    mutuallyExclusive,
    bytes32 reasonHash
);

event TreasuryDisbursed(
    address indexed token,    // address(0) = ETH
    address indexed recipient,
    address indexed spender,
    uint256 amount,
    uint64  roleId,
    bytes32 reasonHash
);

event BreakGlassActivated(
    uint64  indexed roleId,
    address indexed account,
    address indexed actor,
    uint48  validUntil,
    bytes32 reasonHash
);
```

2. **Lớp 2 — Lập chỉ mục & Bảo vệ Quyền riêng tư Metadata Lý do (Off-chain Event Verifier):**
   * **Lọc chỉ mục trực tiếp (Bloom Filter / `eth_getLogs`):** Nhờ đánh dấu `indexed` trên `roleId`, `account`/`recipient`, và `actor`/`spender`, indexer ngoài chuỗi (hoặc node RPC) truy xuất trực tiếp toàn bộ lịch sử của một chủ thể hoặc vai trò và sắp xếp theo thứ tự `(blockNumber, logIndex)`.
   * Hỗ trợ 4 truy vấn kiểm toán chuẩn: *(1) Snapshot quyền hiện tại*, *(2) Tái dựng trạng thái quyền tại mốc thời gian quá khứ $T$ (Point-in-Time Reconstruction)*, *(3) Truy vết trách nhiệm (`actor` + `reasonHash`)*, và *(4) Cảnh báo khẩn (`BreakGlassActivated`, `RoleEpochBumped`, `TargetClosed`, `OperationCanceled`)*.
   * **Zero Plaintext PII On-Chain:** Mọi lý do chi tiêu/cấp quyền/thu hồi nhạy cảm (VD: tên nhà thầu, hợp đồng cá nhân) không ghi chuỗi rõ lên chuỗi mà dùng **Salted Commitment** `reasonHash = keccak256(abi.encodePacked(salt, offchainReasonJSON))`.
   * *Ghi chú đánh đổi:* So với mô hình lưu thêm `auditSeq`/`auditHeadHash` hay con trỏ ngược on-chain (kiểu ERC-1056), thiết kế thuần `emit event` giúp tiết kiệm đáng kể chi phí Gas (`0 SSTORE` cho audit) và đơn giản hóa bề mặt hợp đồng, đồng thời vẫn đảm bảo tính bất biến ở tầng đồng thuận Ethereum (đổi lại cần tin tưởng RPC/indexer hoặc tự chạy Archive/Light Node để xác minh Merkle receipt proof khi kiểm toán độc lập).

---

## 8. ĐẶC TẢ MODULE HỢP ĐỒNG THÔNG MINH (BLUEPRINT CHO NHIỆM VỤ 4)

### 8.1. Sơ đồ Lớp Hợp đồng (Class Diagram)

```mermaid
classDiagram
    class GovernanceToken {
        <<ERC20Votes>>
        +delegate(address delegatee)
        +getPastVotes(address account, uint256 blockNumber) uint256
    }

    class LinearVotingDAO {
        +GovernanceToken governanceToken
        +DAOAccessManager accessManager
        +propose(target, data, descriptionHash) uint256
        +castVote(proposalId, support) uint256
        +queueProposal(proposalId) bytes32
        +executeProposal(proposalId)
    }

    class IEligibilityHook {
        <<interface>>
        +isEligible(address account, uint64 roleId) bool
    }

    class AuditTrailBase {
        <<abstract>>
        +event RolePolicyGranted(...)
        +event RolePolicyRevoked(...)
        +event RolePolicyUnsuspended(...)
        +event RoleEpochBumped(...)
        +event SoDPolicyUpdated(...)
        +event TreasuryDisbursed(...)
        +event BreakGlassActivated(...)
    }

    class DAOAccessManager {
        +mapping roleGrantExt
        +mapping rolePolicyExt
        +mapping sodConflicts
        +EnumerableSet admins
        +grantRoleWithPolicy(...)
        +revokeRoleWithReason(...)
        +renounceRoleWithReason(...)
        +suspendRole(...)
        +unsuspendRole(...)
        +bumpRoleEpoch(...)
        +setSoDConflict(...)
        +setRoleEligibilityHook(...)
        +canCall(caller, target, selector)
    }

    class TreasuryPolicyModule {
        +ISafe safeVault
        +mapping allowances
        +mapping whitelistedRecipients
        +disburseETH(...)
        +disburseERC20(...)
        +setAllowance(...)
        +setWhitelistedRecipient(...)
    }

    class TreasurySafetyGuard {
        +bool emergencyFrozen
        +uint256 hardSingleTxCap
        +uint256 minEthReserve
        +checkTransaction(...)
        +checkAfterExecution(...)
        +checkModuleTransaction(...)
        +checkAfterModuleExecution(...)
        +setEmergencyFreeze(bool)
    }

    class SafeSmartAccount {
        +execTransaction(...)
        +execTransactionFromModule(...)
        +addOwnerWithThreshold(...)
        +removeOwner(...)
        +enableModule(...)
        +disableModule(...)
        +setGuard(...)
        +setModuleGuard(...)
    }

    AuditTrailBase <|-- DAOAccessManager
    LinearVotingDAO --> GovernanceToken : "Snapshot Checkpoints (1 token = 1 vote)"
    LinearVotingDAO --> DAOAccessManager : "DAO_EXECUTOR_ROLE (Timelock)"
    DAOAccessManager ..> IEligibilityHook : "Optional Hook (staticcall)"
    TreasuryPolicyModule --> DAOAccessManager : "OpenZeppelin AccessManaged (restricted)"
    TreasuryPolicyModule --> SafeSmartAccount : "execTransactionFromModule (CALL only)"
    SafeSmartAccount <--> TreasurySafetyGuard : "ITransactionGuard + IModuleGuard"
```

### 8.2. Dự toán Chi phí Gas Sơ bộ (Cơ sở Thực nghiệm cho Nhiệm vụ 4 & 5)

| Thao tác | Thành phần Storage / Log chính | Ước lượng Gas (EVM Cancun) | Ghi chú Tối ưu |
| :--- | :--- | :---: | :--- |
| `canCall(...)` *(off-chain `eth_call`)* | 2–3 `SLOAD` (OZ `Access` + 1 slot `RoleGrantExt`) | **0 Gas** (off-chain) / ~5.500–8.000 Gas (on-chain) | Nén mở rộng vào nửa slot (128 bit) |
| `grantRoleWithPolicy(...)` | OZ `Access` + `RoleGrantExt` + `LOG4` | ~60.000 – 80.000 Gas | Không tốn `SSTORE` cho audit log |
| `revokeRoleWithReason(...)` | Cập nhật trạng thái + `LOG4` | ~30.000 – 40.000 Gas | Tức thì, $O(1)$ |
| `bumpRoleEpoch(...)` *(thu hồi 10.000 user)* | 1 `SSTORE` (`currentEpoch++`) + `LOG4` | **~28.000 Gas cố định** | Xóa hoàn toàn nguy cơ vượt Block Gas Limit |
| `disburseETH(...)` *(qua Module + Safe + Guard)* | `restricted` (`canCall`) + Allowance + `Safe.execTransactionFromModule` + `IModuleGuard` | ~95.000 – 130.000 Gas | 100% cưỡng chế nguyên tử on-chain, không cần máy chủ off-chain |
| `castVote(...)` *(Linear Voting)* | Đọc `ERC20Votes` Checkpoints tại `snapshotBlock` + ghi phiếu | ~55.000 – 75.000 Gas | Đơn giản, bất biến Sybil tự nhiên |

---

## 9. BẤT BIẾN BẢO MẬT (SECURITY INVARIANTS) & MA TRẬN MỐI ĐE DỌA

### 9.1. Bảy Bất biến Hệ thống Bắt buộc (Kiểm chứng bằng Foundry Invariant Tests ở Nhiệm vụ 4)

1. **`INV-1` (Zero Unauthorized Treasury Movement):** Không một wei ETH hay token ERC-20 nào rời khỏi `SafeSmartAccount` qua `TreasuryPolicyModule` nếu tại đúng thời điểm gọi `DAOAccessManager.canCall(...)` trả về không hợp lệ, vượt `PeriodicAllowance`, hoặc không thuộc whitelist.
2. **`INV-2` (SoD Preservation — Static & Dynamic):** Không tồn tại địa chỉ nào đồng thời kích hoạt thành công hai vai trò xung đột (`GUARDIAN_ROLE` vs `SPENDER_ROLE` / `TREASURY_MANAGER_ROLE`), kể cả trong cửa sổ `grantDelay`, sau `unsuspendRole`, hay sau khi thêm luật SoD hồi tố.
3. **`INV-3` (No Admin Lockout):** Luôn tồn tại ít nhất 1 `ADMIN_ROLE` đang hoạt động vĩnh viễn trên `DAOAccessManager` và luôn thỏa mãn `1 <= threshold <= ownerCount` trên `SafeSmartAccount`.
4. **`INV-4` (Immediate Revocation & Anti-TOCTOU):** Ngay sau khi `revokeRole`, `renounceRole`, `bumpRoleEpoch`, `setTargetClosed`, hoặc `disableModule` xác nhận (hoặc `IEligibilityHook` trả về `false`), mọi yêu cầu mới **và mọi giao dịch đã `schedule()` trước đó** đều phải `revert`.
5. **`INV-5` (Safe Guard Non-Bypassability):** Mọi giao dịch từ Module không bao giờ thực thi được `DELEGATECALL`, không bao giờ gọi ngược vào chính địa chỉ `Safe` để tự sửa `owners`/`modules`/`guards`, và không bao giờ làm số dư Safe tụt dưới `minEthReserve`.
6. **`INV-6` (Snapshot & Sybil Invariance in Linear Voting):** Chuyển/vay nóng token sau `snapshotBlock` không làm tăng quyền biểu quyết; tách token sang nhiều ví giữ nguyên tổng phiếu bầu (`1 token = 1 vote`), và mỗi cử tri chỉ bỏ phiếu tối đa 1 lần cho mỗi đề xuất.
7. **`INV-7` (Event Audit Completeness & Privacy):** Mọi thay đổi quyền và giao dịch kho quỹ đều phát sự kiện chuẩn hóa có chỉ mục (`RolePolicy*`, `RoleEpochBumped`, `TreasuryDisbursed`, `BreakGlassActivated`, sự kiện OZ & Safe) và không lưu PII bản rõ trên chuỗi (chỉ lưu salted `reasonHash`).

### 9.2. Ma trận Mối đe dọa & Biện pháp Phòng thủ

| Mối đe dọa / Vector tấn công | Mức độ | Cơ chế Khai thác | Biện pháp Phòng thủ trong Thiết kế |
| :--- | :---: | :--- | :--- |
| **Flash-Loan Governance Takeover** | Nghiêm trọng | Vay nóng lượng lớn token trong 1 tx để thông qua đề xuất rút cạn kho quỹ | Chốt quyền bầu tại **`snapshotBlock` (`ERC20Votes`)** + bắt buộc đi qua **Timelock 48h** trên `DAOAccessManager` để `GUARDIAN_ROLE` gọi `cancel()` |
| **Safe Module bị lỗi / chiếm quyền** | Nghiêm trọng | Module lạm quyền gọi `DELEGATECALL` hoặc tự thêm `owner` vào Safe | **`TreasurySafetyGuard` (`IModuleGuard`)** khóa cứng: cấm `DELEGATECALL`, cấm `to == safe`, chặn trần tx và hậu kiểm `minEthReserve` |
| **Thông đồng / Kiêm nhiệm Chi tiêu & Giám sát** | Cao | 1 nhân sự giữ cả `SPENDER_ROLE` (hoặc `TREASURY_MANAGER_ROLE`) và `GUARDIAN_ROLE` để tự rút tiền và vô hiệu hóa cơ chế giám sát | Cưỡng chế **Static + Dynamic SoD** ở cả `grantRole`, `unsuspendRole` và `canCall` |
| **Lỗ hổng TOCTOU qua Timelock** | Cao | Đã `schedule()` lệnh lớn, bị thu hồi quyền trước khi hết Timelock nhưng vẫn gọi `execute()` | `execute()` / `consumeScheduledOp()` chạy lại toàn bộ bước kiểm tra quyền + `epoch` tại thời điểm thực thi + `GUARDIAN.cancel()` |
| **Reentrancy vượt hạn mức / lượt dùng** | Cao | Hợp đồng nhận tiền gọi tái nhập vào `disburseETH()` để rút vượt `PeriodicAllowance` hoặc `usesRemaining` | Tuân thủ **CEI** (trừ `spentInPeriod` & `usesRemaining` trước khi gọi Safe) + `ReentrancyGuard` |
| **Gas Limit DoS khi thu hồi hàng loạt** | Trung bình | Lặp `for` thu hồi toàn bộ `SPENDER_ROLE` khi sự cố diện rộng | Cơ chế **`bumpRoleEpoch` ($O(1)$)** — 1 lệnh `SSTORE` vô hiệu hóa toàn bộ vai trò cũ |
| **Lộ thông tin nhạy cảm (PII) trên Public Chain** | Trung bình | Ghi trực tiếp tên nhà thầu, nội dung hợp đồng vào nhật ký on-chain | Chỉ lưu **Salted `reasonHash`** (`keccak256(salt || json)`) trong event và đối chiếu ngoài chuỗi |

---

## 10. LỘ TRÌNH TRIỂN KHAI & KIỂM THỬ (IMPLEMENTATION PLAN CHO NHIỆM VỤ 4)

Toàn bộ phần hiện thực hóa ở **Nhiệm vụ 4** sử dụng **Foundry** (`forge`, `anvil`, `cast`, Solidity `^0.8.24`) kết hợp thư viện chính thức **`@openzeppelin/contracts` v5.x** và **Safe Smart Account v1.5** (hoặc giao diện tương thích 100% với mã nguồn `Safe_Gnosis/` trong repo), chia làm 5 giai đoạn:

### Giai đoạn 1: Khởi tạo Foundry & Lớp Nền Tảng (Governance Token + Audit Base)
* Cài đặt `@openzeppelin/contracts` (tận dụng trực tiếp `AccessManager`, `AccessManaged`, `ERC20Votes`, `EnumerableSet`, `ReentrancyGuard`).
* Viết `src/governance/GovernanceToken.sol` (kế thừa `ERC20Votes` hỗ trợ `Checkpoints` snapshot) và `src/interfaces/IEligibilityHook.sol` (hook tùy chọn).
* Viết `src/audit/AuditTrailBase.sol` (bộ sự kiện kiểm toán có chỉ mục `LOG4` và hằng số `REVOKE_*`, không tốn `SSTORE`).
* **Nghiệm thu:** `forge build` sạch; xác minh `RoleGrantExt` đóng gói đúng 1 slot bằng `forge inspect`.

### Giai đoạn 2: Xây dựng Lõi IAM (`DAOAccessManager.sol`)
* Kế thừa `OpenZeppelin AccessManager`, ghi đè `_grantRole`, `_revokeRole`, `hasRole`, `canCall` để tích hợp `RoleGrantExt` (`validUntil`, `usesRemaining`, `grantEpoch`, `status`), `Static + Dynamic SoD`, `IEligibilityHook` (tùy chọn), `bumpRoleEpoch` ($O(1)$), `suspendRole`/`unsuspendRole`, `LastAdminLockout` và `AuditTrailBase`.
* **Nghiệm thu:** Tương thích hoàn toàn với `IAccessManager` của OpenZeppelin và toàn bộ sự kiện chuẩn.

### Giai đoạn 3: Tích hợp Safe Smart Account v1.5 + `TreasuryPolicyModule` + `TreasurySafetyGuard`
* Triển khai/tích hợp `Safe` (`OwnerManager`, `ModuleManager`, `GuardManager` từ `safe-smart-account` v1.5) với Hội đồng 3-of-5 owners.
* Viết `src/treasury/TreasuryPolicyModule.sol` (kế thừa `OpenZeppelin AccessManaged`, gắn modifier `restricted` trên mọi hàm `external`, tích hợp `PeriodicAllowance` và whitelist người nhận; mọi giao dịch cần độ trễ sử dụng trực tiếp `schedule -> execute` của `DAOAccessManager`).
* Viết `src/treasury/TreasurySafetyGuard.sol` (hiện thực cả `ITransactionGuard` lẫn `IModuleGuard` với 4 luật bất biến cứng).
* Kết nối: `Safe.enableModule(TreasuryPolicyModule)`, `Safe.setGuard(TreasurySafetyGuard)`, `Safe.setModuleGuard(TreasurySafetyGuard)`, và cấu hình toàn bộ `(target, selector) -> roleId` trên `DAOAccessManager`.

### Giai đoạn 4: Xây dựng `LinearVotingDAO.sol` & Bộ Kiểm thử Toàn diện
* Viết `src/governance/LinearVotingDAO.sol` (tạo đề xuất, chốt snapshot `ERC20Votes`, bỏ phiếu `1 token = 1 vote`, xếp lịch `schedule` + `execute` qua `DAO_EXECUTOR_ROLE` trên `DAOAccessManager`).
* Viết 4 nhóm test trong `test/`:
  1. **Functional Tests:** Luồng trọn vẹn từ bỏ phiếu Linear Voting $\rightarrow$ Timelock (`schedule -> execute`) $\rightarrow$ cấp `SPENDER_ROLE` $\rightarrow$ giải ngân trong hạn mức (`disburseETH`/`disburseERC20`) $\rightarrow$ `GUARDIAN_ROLE` hủy lệnh chờ `cancel()` $\rightarrow$ Break-Glass 1 lần.
  2. **Revocation & Attack Tests:** Thu hồi tức thì, `renounceRole`, thu hồi động qua `MockEligibilityHook`, `bumpRoleEpoch` thu hồi hàng loạt $O(1)$, tấn công **Flash-Loan Voting**, **SoD Violation**, **TOCTOU Timelock**, **Admin Lockout**, **Module `DELEGATECALL` / Self-Mutation** (bị `TreasurySafetyGuard` chặn), **Reserve Floor Breach** và **Reentrancy**.
  3. **Stateful Invariant Tests:** Fuzzing kiểm chứng tự động 6 bất biến `INV-1` đến `INV-6` (bất biến `INV-7` kiểm chứng ở Giai đoạn 5).
  4. **Gas Benchmark (`forge test --gas-report`):** Thu thập số liệu thực tế phục vụ **Nhiệm vụ 5**.

### Giai đoạn 5: Demo Xác minh Lịch sử Kiểm toán Ngoài chuỗi (Off-chain Event Audit Verifier)
* Viết script đọc logs từ mạng local (`Anvil`), lọc sự kiện theo chỉ mục (`RolePolicyGranted`, `RolePolicyRevoked`, `RoleEpochBumped`, `TreasuryDisbursed`, `BreakGlassActivated`, `TargetClosed`, `OperationCanceled`), tái dựng trạng thái quyền tại mốc thời gian quá khứ $T$, và đối chiếu salted `reasonHash` với dữ liệu ngoài chuỗi.

---

## 11. KẾT NỐI CHẶT CHẼ SANG NHIỆM VỤ 5

Thiết kế trên mở đường trực tiếp cho phần phân tích đánh đổi ở **Nhiệm vụ 5**:
1. **Quyền riêng tư (Privacy):** Phân tích lý do bài toán *On-chain Native* (Kho quỹ DAO) tránh được nghịch lý bảo mật quyền đọc của dữ liệu off-chain, nhưng vẫn đối mặt bài toán lộ đồ thị giao dịch/bỏ phiếu trên Public Chain (giải pháp nâng cao: Salted `reasonHash`, **ZKP / Shielded Voting** che phiếu bầu, hoặc Permissioned Besu cho tổ chức).
2. **Quản lý khóa (Key Management):** Đối chiếu cơ chế phân tán rủi ro khóa bằng **Safe Multi-sig $M$-of-$N$** + **`Grant Delay`** + **`GUARDIAN_ROLE`** + **`renounceRole`** + thu hồi khóa qua `Safe.swapOwner()`, cùng thách thức khôi phục khóa cá nhân (Social Recovery / MPC / Account Abstraction).
3. **Chi phí giao dịch (Gas Cost):** Phân tích số liệu thực nghiệm từ `forge test --gas-report` cho nén slot `RoleGrantExt`, thu hồi hàng loạt $O(1)$ (`bumpRoleEpoch`), chi phí thêm của `IModuleGuard` và Event-based Audit Trail (`0 SSTORE`) so với lưu mảng `storage` hoặc hash-chain on-chain.
4. **Khả năng mở rộng (Scalability):** Đánh giá độ trễ xác nhận khối, triển khai Safe + OpenZeppelin trên **Layer 2 Rollups (Arbitrum, Optimism, Base)** để giảm Gas 10–100 lần, và đánh đổi khi mở rộng biểu quyết DAO sang bỏ phiếu off-chain kết hợp xác minh on-chain (Snapshot / Zodiac Reality).
