# NGHIÊN CỨU KHẢ NĂNG ỨNG DỤNG BLOCKCHAIN VÀ SMART CONTRACT TRONG QUẢN LÝ CHÍNH SÁCH TRUY CẬP

> **Đề tài 5 – Nhiệm vụ 2:** _Tìm hiểu khả năng ứng dụng Blockchain và hợp đồng thông minh (Smart Contract) trong quản lý chính sách truy cập._
> **Định hướng nghiên cứu:** Kế thừa bối cảnh tổng thể 4 tầng **IAAA** từ [`NghienCuu_QuanLyDanhTinh_KiemSoatTruyCap_TruyenThong.md`](./NghienCuu_QuanLyDanhTinh_KiemSoatTruyCap_TruyenThong.md), tài liệu làm rõ ranh giới thực tế trên Blockchain: tầng **I + A1** do hạ tầng ví/mật mã (`msg.sender`/ECDSA) hoặc hệ thống DID/VC (như **EUROPEUM-EDIC / EBSI**) đảm nhiệm, còn **trọng tâm của Smart Contract nằm ở tầng A2 (cấp quyền, thu hồi quyền, kiểm tra quyền trước thao tác) và tầng A3 (ghi nhận lịch sử thay đổi quyền bằng `emit event`)** — nối thẳng sang Nhiệm vụ 3 và Nhiệm vụ 4.
> **Kho tài liệu gốc:** [`Tài liệu/BlockchainAccessControl/`](<./Tài%20liệu/BlockchainAccessControl/README_TAI_LIEU.md>)

---

## 1. VỊ TRÍ CỦA BLOCKCHAIN & SMART CONTRACT TRONG QUẢN LÝ CHÍNH SÁCH TRUY CẬP

### 1.1. Tách rạch ròi vai trò: Nền tảng I + A1 vs. Trọng tâm Smart Contract (A2 + A3)

Khi chuyển từ hệ thống IAM truyền thống sang Blockchain, **không nhất thiết phải ép Smart Contract gánh cả 4 tầng IAAA**:

- **Tầng I + A1 (Nhận diện & Xác thực — Đã có sẵn ở tầng nền / ngoài chuỗi):**
  - Ở mức cơ bản, giao thức Blockchain đã cung cấp sẵn định danh mật mã (địa chỉ ví EOA) và xác thực chữ ký ECDSA trên từng giao dịch (`msg.sender`).
  - Ở mức chuẩn hóa và pháp lý, các chuẩn **`ERC-1056`** (`did:ethr`), **`ERC-4361`** (SIWE — đăng nhập bằng chữ ký ví), **`ERC-1271`** (xác thực chữ ký cho Smart Account), **`ERC-5192`** (Soulbound Token không chuyển nhượng) và hạ tầng **EUROPEUM-EDIC / EBSI** (W3C DID + Verifiable Credentials) giải quyết trọn vẹn bài toán danh tính và độ tin cậy tổ chức phát hành.
- **Tầng A2 + A3 (Ủy quyền & Kiểm toán — Trọng tâm của Smart Contract):**
  - **A2 (Authorization):** Smart Contract lưu tập luật RBAC/ABAC, thực thi cơ chế **cấp quyền**, **thu hồi quyền**, và **kiểm tra quyền bắt buộc trước khi cho phép thực hiện thao tác**.
  - **A3 (Accounting / Auditing):** Mọi biến động quyền và kết quả thực thi được ghi nhận bất biến thông qua **Solidity `emit event`** kèm chữ ký người gọi và `block.timestamp`, xóa bỏ nguy cơ quản trị viên sửa/xóa nhật ký.

```mermaid
flowchart LR
    subgraph Base["Nền tảng Danh tính & Xác thực (I + A1)"]
        direction TB
        Wallet["Ví EOA (ECDSA) / Smart Account (ERC-1271)"]
        DID["Chuẩn DID & VC\n(EUROPEUM-EDIC EBSI / ERC-1056 / ERC-4361 / ERC-5192)"]
    end

    subgraph SC["Trọng tâm Smart Contract (A2 + A3)"]
        direction TB
        Policy["A2 — Quản lý Chính sách (PAP / PDP)\n(OpenZeppelin AccessControl & AccessManager\nHats Protocol / Safe + Zodiac Roles / ABAC)"]
        Check["A2 — Cưỡng chế Trước Thao tác (PEP)\n(onlyRole / restricted / ITransactionGuard / _authorize)"]
        Audit["A3 — Ghi nhận Lịch sử Bất biến\n(emit event với indexed topics -> Logs Bloom Filter)"]

        Policy --> Check
        Policy -->|"Cấp / Thu hồi / Đổi luật"| Audit
        Check -->|"Kết quả thực thi"| Audit
    end

    Base -->|"msg.sender / Chữ ký / VP hợp lệ"| Check
```

---

## 2. HỆ SINH THÁI THƯ VIỆN, CHUẨN SMART CONTRACT & MÔ HÌNH CHO A2 + A3

### 2.1. Thư viện Chuẩn Công nghiệp: OpenZeppelin Contracts v5.x

**OpenZeppelin** cung cấp hai cấp độ kiến trúc phân quyền được kiểm toán và sử dụng rộng rãi nhất trên EVM (`OpenZeppelin_AccessControl.sol`, `AccessManager.sol`, `AccessManaged.sol`):

- **`AccessControl.sol` (RBAC cục bộ cho từng hợp đồng):**
  - Mỗi vai trò là một mã băm `bytes32` (vd. `keccak256("MINTER_ROLE")`), lưu trong `mapping(bytes32 => RoleData)` gồm `hasRole` và `adminRole` (mặc định `DEFAULT_ADMIN_ROLE = 0x00`).
  - Cung cấp đầy đủ vòng đời quyền: `onlyRole(role)` (kiểm tra trước thao tác), `grantRole()`, `revokeRole()`, `renounceRole()` (tự từ bỏ quyền khi lộ khóa) và bộ sự kiện chuẩn `RoleGranted`, `RoleRevoked`, `RoleAdminChanged`.
- **`AccessManager.sol` & `AccessManaged.sol` (cross contract RBAC):**
  - Tách toàn bộ tầng quản trị quyền sang một hợp đồng `AccessManager` duy nhất; các hợp đồng đích kế thừa `AccessManaged` và gắn modifier `restricted` lên hàm `external`.
  - Phân quyền mịn theo từng cặp `(target contract, bytes4 selector) -> uint64 roleId`, bổ sung 4 lớp phòng vệ:
    1. **`Grant Delay`:** Thời gian chờ bắt buộc trước khi vai trò mới cấp có hiệu lực.
    2. **`Execution Delay` (Timelock):** Thao tác nhạy cảm phải gọi `schedule()` trước rồi mới `execute()` sau thời gian trễ.
    3. **`Guardian Role`:** Vai trò giám sát độc lập có quyền `cancel()` thao tác nguy hiểm đang chờ (hiện thực **Separation of Duties — SoD**).
    4. **`setTargetClosed` (Circuit Breaker):** Đóng băng khẩn cấp hợp đồng đích khi phát hiện sự cố mà không xóa cấu hình quyền.

### 2.2. Thư viện Cây Vai trò Lập trình được: Hats Protocol

- **`HatsProtocol_Hats.sol` & `HatsProtocol_HatsAccessControl.sol`:** Biểu diễn cơ cấu tổ chức thành **cây vai trò phân cấp** bằng token **ERC-1155 không chuyển nhượng** (`hatId` mã hóa vị trí từ `TopHat` xuống nhánh con).
- Hai mô-đun lập trình được khắc phục điểm yếu _"vai trò tĩnh"_ của RBAC truyền thống:
  - **`Eligibility Module` (`IHatsEligibility`):** Kiểm tra động điều kiện hợp lệ và trạng thái uy tín (`standing`) — quyền tự động vô hiệu hóa ngay khi không còn đạt điều kiện mà không cần giao dịch thu hồi thủ công.
  - **`Toggle Module` (`IHatsToggle`):** Bật/tắt cả nhánh vai trò theo ngữ cảnh vận hành.

### 2.3. Các Mô hình ABAC & Kiến trúc Lai trong Nghiên cứu Học thuật

Bên cạnh RBAC công nghiệp, các nghiên cứu khoa học mở rộng Smart Contract sang **ABAC** và **kiến trúc lai** cho các miền phức tạp (IoT, Smart Cities, Y tế, Doanh nghiệp):

- **ABAC 4 hợp đồng (`arXiv:2009.02933` — Zhang et al.):** Tách 4 hợp đồng trên Ethereum gồm **SAMC** (thuộc tính chủ thể), **OAMC** (thuộc tính đối tượng), **PMC** (chính sách ABAC nhiều-nhiều kèm `startTime`–`endTime`) và **ACC** (đánh giá truy cập).
- **Phát hiện Hành vi Bất thường Động (`arXiv:1802.04410` — Zhang et al.):** Bổ sung **Judge Contract (JC)** bên cạnh **ACC** và **Register Contract (RC)** để tự động phạt chặn truy cập theo hàm mũ thời gian (1 phút $\rightarrow$ 2 phút $\rightarrow$ 4 phút...) khi phát hiện lạm dụng.
- **Multi-Authority ABAC (`arXiv:1903.07009` — Guo et al.):** Nhiều cơ quan độc lập cùng xác thực thuộc tính; Smart Contract đánh giá chính sách `AND-gate` có ký tự đại diện `*`.
- **ABAC trên Permissioned Blockchain (`arXiv:2006.04384` — Rouhani et al.):** Triển khai trên **Hyperledger Fabric** (Chaincode + kênh riêng tư) nhằm loại bỏ phí Gas và kiểm soát phạm vi hiển thị dữ liệu.
- **Kiến trúc Lai tối ưu Gas, Quyền riêng tư & Dữ liệu Off-chain:** **SMACS (`arXiv:2003.07495`)** đánh giá luật phức tạp ngoài chuỗi và cấp **Access Token 86-byte** có chữ ký để Smart Contract gọi `verify()` chi phí thấp; **QAE-BAC (`arXiv:2510.21124`)** đồng thiết kế 5 hợp đồng với ẩn danh định lượng $(r, t)$-Anonymity chống tái định danh qua thuộc tính; **Threshold Network / Umbral PRE** (`NuCypher_Umbral_Threshold_PRE_Whitepaper.pdf`) dùng mật mã tái mã hóa ngưỡng $t$-of-$N$ để bảo vệ dữ liệu tĩnh lưu off-chain.

### 2.4. Cơ chế Ghi nhận Lịch sử Thay đổi Quyền (Tầng A3): Raw Tx vs. `emit event` vs. Storage

Mặc dù mọi giao dịch đều đã lưu trên Blockchain, **giao dịch thô (raw transaction) chỉ chứa `calldata` nhị phân rất khó lọc và truy vấn trực tiếp**. Do đó, trên EVM có 3 phương án ghi nhận lịch sử với sự đánh đổi rõ rệt:

| Phương án ghi lịch sử                                                  | Cơ chế lưu trữ trên EVM                           |                      Chi phí Gas                      | Khả năng truy vấn                                                                              | Đánh giá áp dụng                                                                                                                                         |
| :-------------------------------------------------------------------------- | :----------------------------------------------------- | :-----------------------------------------------------: | :------------------------------------------------------------------------------------------------ | :------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Giao dịch thô (Raw Tx)**                                          | Chỉ lưu `calldata` trong block.                    |                 Không phát sinh thêm                 | Rất kém (phải quét & giải mã toàn bộ block).                                              | Không đủ cho hệ thống kiểm toán thực tế.                                                                                                             |
| **`emit event` với `indexed` topics** _(Khuyến nghị chuẩn)_ | Ghi vào _Transaction Receipts / Logs Bloom Filter_. | **Rất thấp** (rẻ hơn `SSTORE` nhiều lần). | Rất tốt từ off-chain (dApp, Etherscan, The Graph lọc theo `role`, `account`, `sender`). | **Chuẩn thực tế (de facto standard)** theo giao diện `IAccessControl` của OpenZeppelin (`RoleGranted`, `RoleRevoked`, `RoleAdminChanged`). |
| **Mảng lịch sử trong `storage`**                                 | Ghi từng bản ghi struct vào `storage` on-chain.   | **Rất cao** (tốn ~20.000 Gas / slot ghi mới). | Đọc được trực tiếp từ bên trong Smart Contract khác.                                    | Chỉ dùng bổ sung khi nghiệp vụ bắt buộc phải đọc lại lịch sử ngay trong hàm Solidity.                                                           |

---

## 3. CASE STUDY THỰC TẾ: SAFE + ZODIAC ROLES (A2 + A3) KẾT HỢP NỀN TẢNG DANH TÍNH EUROPEUM-EDIC / EBSI (I + A1)

### 3.1. Trọng tâm A2 + A3: Safe (Gnosis Safe) + Zodiac Roles Modifier & Transaction Guards

**Safe** là chuẩn công nghiệp về **Smart Account** trên Public EVM; khi kết hợp **Zodiac Roles Modifier** (Gnosis Guild), hệ thống hiện thực trọn vẹn bài toán **cấp quyền, thu hồi quyền, kiểm tra quyền trước thao tác và ghi nhận lịch sử** ở mức sản xuất thực tế (`Safe_Gnosis/Safe.sol`, `OwnerManager.sol`, `ModuleManager.sol`, `GuardManager.sol`, `Zodiac_Roles.sol`, `Zodiac_Authorization.sol`):

- **Ủy quyền Đa chữ ký (`Safe.sol` & `OwnerManager.sol`):** Quản lý danh sách chủ sở hữu bằng danh sách liên kết $O(1)$ kèm ngưỡng $M$-of-$N$. Hàm `execTransaction()` băm giao dịch theo **EIP-712** với `nonce++` chống replay và gọi `checkSignatures()` xác minh đủ $M$ chữ ký (hỗ trợ EOA ECDSA, hợp đồng **`ERC-1271`** và hash duyệt trước).
- **Tiền kiểm / Hậu kiểm (`GuardManager.sol` & `ITransactionGuard`):** Mọi giao dịch qua Safe bắt buộc đi qua `checkTransaction(...)` trước khi chạy và `checkAfterExecution(txHash, success)` sau khi chạy — áp đặt các luật bất biến cấp tài khoản (cấm `DELEGATECALL` trái phép, chặn chuyển tiền ngoài whitelist).
- **Chính sách Mịn RBAC/ABAC & Hạn mức (`Zodiac_Roles.sol` & `Zodiac_Authorization.sol`):** Gắn vào Safe qua `ModuleManager.sol`, cho phép thành viên mang vai trò thực thi thao tác trong phạm vi cấp phép mà không cần gom đủ $M$-of-$N$ chữ ký mỗi lần. Luồng `_execWithRole()` thực hiện 3 bước:
  1. **`_authenticate(roleKey)`:** Xác thực tư cách thành viên (hỗ trợ gọi trực tiếp `execTransactionWithRole` hoặc ký ủy quyền ngoài chuỗi EIP-712/`ERC-1271` kèm `salt` chống replay qua `execTransactionWithSignature`).
  2. **`_authorize(...)`:** Giải gói giao dịch gộp `MultiSend` qua `ITransactionUnwrapper`; phân giải phạm vi `Clearance` (`Target` / `Function` / `Global`) bằng khóa nén bit `[20B address | 8B discriminator | 4B selector]`; kiểm tra cờ thao tác (`bit 0`: `Send` ETH, `bit 1`: `DelegateCall`); và đánh giá **Condition Tree** trên từng tham số `calldata` bằng `ConditionEvaluator.evaluate()`.
  3. **`_persist(...)`:** Thực thi qua `IAvatar(target).execTransactionFromModule(...)` và trừ nguyên tử hạn mức chi tiêu (**Allowances/Quotas** tự nạp lại theo chu kỳ).
- **Ghi nhận Lịch sử Bất biến (A3):** Phát đầy đủ sự kiện `SafeSetup`, `AddedOwner`, `RemovedOwner`, `ChangedThreshold`, `EnabledModule`, `DisabledModule`, `ChangedGuard`, `ExecutionSuccess`, `ExecutionFailure` cùng các sự kiện thay đổi vai trò của Zodiac.

### 3.2. Nền tảng Danh tính & Xác thực Bổ trợ (I + A1): EUROPEUM-EDIC / EBSI

Để giải quyết bài toán _"làm sao biết chủ nhân địa chỉ ví thực sự thuộc tổ chức nào"_ trong môi trường đa tổ chức/chính phủ, **EBSI** (hạ tầng Blockchain dịch vụ công Liên minh Châu Âu do **EUROPEUM-EDIC** vận hành trên **Hyperledger Besu** – Permissioned EVM PoA, tuân thủ **eIDAS 2.0 / GDPR**) cung cấp lớp **I + A1** hoàn chỉnh (`EBSI_Europeum/arXiv_2212.03218`, `arXiv_2210.02987`, `arXiv_2512.23383`):

- **Chuỗi Tin cậy Phân cấp (`RTAO -> TAO -> TI`):** Neo công khai trên 3 Smart Contract cốt lõi — **DID Registry (`did:ebsi`)**, **Trusted Issuers Registry (TIR)** (`setAttributeData`, `addIssuerProxy`, bảo vệ thao tác ghi bằng **OID4VP**) và **Trusted Schemas Registry**.
- **Quyền riêng tư & Thu hồi kép:** Người dùng giữ **Verifiable Credentials (VC)** cục bộ trong ví (không lưu PII lên chuỗi), xuất trình **Verifiable Presentation (VP)** qua **OID4VP** không gây _Phone-home_; bên xác minh kiểm tra read-only (0 Gas) trên TIR và **Bitstring Status List**.

### 3.3. Cầu nối Tích hợp EUROPEUM/EBSI (I + A1) $\leftrightarrow$ Safe + Zodiac Roles (A2 + A3)

```mermaid
sequenceDiagram
    autonumber
    actor User as Người dùng (Ví DID + Ví EVM)
    participant TI as Tổ chức Cấp phát (TI trên EBSI)
    participant EBSI as EBSI Registries (DID / TIR / Status)
    participant Verifier as OID4VP Verifier / Quản trị Role
    participant Zodiac as Zodiac Roles Modifier (Public EVM)
    participant Safe as Safe Smart Account + Guard

    Note over TI,EBSI: Chuỗi tin cậy RTAO -> TAO -> TI đã đăng ký on-chain trên EBSI (Permissioned Besu)
    TI->>User: Cấp Verifiable Credential (VD: Kế toán trưởng / Bác sĩ) lưu cục bộ
    User->>Verifier: Gửi Verifiable Presentation (VP) theo OID4VP kèm địa chỉ ví EVM
    Verifier->>EBSI: Truy vấn Read-only: DID Registry, TIR & Status List (0 Gas)
    EBSI-->>Verifier: Hợp lệ (Chưa bị thu hồi ở cấp TI lẫn cấp VC)
    Verifier->>Zodiac: Giao dịch gán địa chỉ ví EVM vào roleKey tương ứng (hoặc cấp EIP-712 RoleTx)
    User->>Zodiac: Gọi execTransactionWithRole(to, value, data, operation, roleKey)
    Note over Zodiac: 1. _authenticate(roleKey) -> 2. _authorize(Scope, Options, Condition Tree)
    Zodiac->>Safe: execTransactionFromModule(to, value, data, operation)
    Note over Safe: ITransactionGuard kiểm tra tiền/hậu điều kiện -> Thực thi & emit Audit Events
    Safe-->>User: Hoàn tất thao tác + Ghi lịch sử bất biến on-chain
```

- **Lưu ý bảo mật khi tích hợp:** (1) Bảo vệ cầu nối _Verifier_ bằng đa chữ ký hoặc ZKP xác minh VC trực tiếp on-chain; (2) Khóa chặt cờ `DelegateCall` và bật `ITransactionGuard` vì Module trên Safe có thể vượt ngưỡng $M$-of-$N$; (3) Tránh dùng chung 1 ví EVM công khai cho nhiều vai trò để giảm nguy cơ liên kết danh tính (_Linkability_).

---

## 4. SO SÁNH ĐỐI CHIẾU CÁC GIAO THỨC & THƯ VIỆN TIÊU BIỂU

| Tiêu chí so sánh              | Safe + Zodiac Roles & Guards                                                | OpenZeppelin `AccessManager`                                               | Hats Protocol                                                                  | EUROPEUM-EDIC / EBSI                                                  | Threshold Network (TACo / Umbral PRE)                                                |
| :------------------------------- | :-------------------------------------------------------------------------- | :--------------------------------------------------------------------------- | :----------------------------------------------------------------------------- | :-------------------------------------------------------------------- | :----------------------------------------------------------------------------------- |
| **Vai trò chính**        | **A2 + A3** (Smart Account, Policy Engine, Audit)                     | **A2 + A3** (Thư viện điều phối quyền đa hợp đồng)           | **A2** (Cây vai trò tổ chức lập trình được)                     | **I + A1** (DID, VC, Chuỗi tin cậy Issuer)                    | **A2 (Mật mã)** (Giải mã dữ liệu off-chain)                              |
| **Loại Blockchain**       | Public EVM (Ethereum & L2)                                                  | Public / Private EVM                                                         | Public EVM                                                                     | Permissioned EVM (Hyperledger Besu)                                   | Public EVM + mạng nút Proxy                                                        |
| **Cơ chế cốt lõi**     | Multi-sig $M$-of-$N$, `ITransactionGuard`, Condition Tree, Allowances | `(target, selector) -> uint64 roleId`, Timelock, Guardian, Circuit Breaker | Cây **ERC-1155** không chuyển nhượng + `Eligibility` / `Toggle` | `did:ebsi`, W3C VC, **TIR** (`RTAO->TAO->TI`), OID4VP       | **Umbral Threshold PRE** (`kFrag` $\rightarrow$ `cFrag`, $t$-of-$N$) |
| **Thu hồi quyền**        | `removeOwner`, `disableModule`, `revokeRole` tức thì                | `revokeRole`, `Guardian.cancel()`, `setTargetClosed`                   | `burn` hoặc **tự động** qua `Eligibility`/`Toggle`             | Thu hồi kép: cấp **TIR** và cấp **VC (Status List)** | Thu hồi / hết hạn `kFrag` hoặc điều kiện sai                                |
| **Chi phí Gas kiểm tra** | Tốn Gas giao dịch EVM (thấp trên L2)                                    | Tốn Gas giao dịch EVM (1 staticcall)                                       | 0 Gas đọc ngoài chuỗi; tốn Gas khi gọi on-chain                          | **0 Gas** (read-only trên Besu)                                | **0 Gas** (nút proxy kiểm tra off-chain)                                     |

---

## 5. RỦI RO BẢO MẬT SMART CONTRACT & CẦU NỐI SANG NHIỆM VỤ 3–5

### 5.1. Rủi ro Bảo mật Đặc thù Cần Phòng tránh

1. **Lỗ hổng Access Control trong chính mã Smart Contract:** Nghiên cứu thực nghiệm **ACFIX (`arXiv:2403.06838`)** trên **344.251 hợp đồng thông minh thực tế** (rút ra 49 cặp role-permission phổ biến) cho thấy lỗi phân quyền là nhóm lỗ hổng gây thiệt hại nặng nhất: thiếu modifier kiểm tra quyền, lỗi _Re-initialization_ chiếm quyền Admin, lạm dụng `tx.origin`, hay lỗ hổng `delegatecall`/`Multicall` vượt kiểm tra `selector` (cảnh báo trong `OpenZeppelin_AccessManager.sol`).
2. **Rò rỉ Quyền riêng tư qua Thuộc tính On-chain:** **QAE-BAC (`arXiv:2510.21124`)** chứng minh việc công khai thuộc tính chủ thể và lịch sử truy vấn trên Public Chain dễ bị khai thác để tái định danh (_Re-identification_) và xung đột GDPR _"Right to be Forgotten"_.
3. **Đánh đổi Bất biến vs. Nâng cấp:** Hợp đồng bất biến chống sửa luật ngầm nhưng khó vá lỗi; hợp đồng nâng cấp được mà thiếu **Multi-sig (Safe) + Timelock + Guardian (AccessManager)** sẽ tái tạo điểm lỗi tập trung kiểu cũ.

### 5.2. Cầu nối trực tiếp sang Nhiệm vụ 3, 4 và 5

- **Sang Nhiệm vụ 3 (Thiết kế mô hình cấp quyền, thu hồi quyền & ghi nhận lịch sử):** Thiết kế mô hình phân quyền RBAC kết hợp thuộc tính thời hạn/ngữ cảnh trên Smart Contract, hỗ trợ cấp quyền có kiểm soát, thu hồi tức thì, tự từ bỏ quyền (`renounce`) và ghi lịch sử chuẩn theo quy ước `emit event` (`IAccessControl`).
- **Sang Nhiệm vụ 4 (Xây dựng Smart Contract minh họa kiểm tra quyền trước thao tác):** Kế thừa chuẩn bảo mật từ `OpenZeppelin_AccessControl.sol` / `AccessManager.sol` và mô hình Guard của Safe để viết hợp đồng Solidity hoàn chỉnh có modifier kiểm tra quyền trước khi thực thi thao tác nghiệp vụ, kèm kịch bản kiểm thử đầy đủ.
- **Sang Nhiệm vụ 5 (Phân tích Quyền riêng tư, Quản lý khóa, Chi phí Gas & Khả năng mở rộng):** Khai thác trực tiếp sự đối sánh giữa **EBSI (Permissioned Besu, off-chain VC/GDPR)**, **Safe + Zodiac (Public EVM / L2, Multi-sig khôi phục khóa)**, **SMACS** (86-byte token), và **QAE-BAC** (ZKP & ẩn danh định lượng).

---

## 6. TÀI LIỆU THAM KHẢO CHÍNH

Toàn bộ tài liệu gốc đã được lưu trữ và phân loại tại [`Tài liệu/BlockchainAccessControl/`](<./Tài%20liệu/BlockchainAccessControl/README_TAI_LIEU.md>):

1. **Rouhani & Deters (2019)** — _Blockchain based access control systems: State of the art and challenges_ (`../TraditionalSystem/arXiv_1908.08503_Blockchain_Access_Control_State_of_Art_Challenges.pdf`).
2. **OpenZeppelin Contracts v5.x & Hats Protocol** — `OpenZeppelin_AccessControl.sol`, `OpenZeppelin_AccessManager.sol`, `OpenZeppelin_AccessManaged.sol`, `HatsProtocol_Hats.sol`, `HatsProtocol_HatsAccessControl.sol`.
3. **Safe Global & Gnosis Guild** — `Safe_Gnosis/Safe.sol`, `OwnerManager.sol`, `ModuleManager.sol`, `GuardManager.sol`, `Zodiac_Roles.sol`, `Zodiac_Authorization.sol`, `Zodiac_Membership.sol`, `Zodiac_RoleTx.sol`.
4. **EUROPEUM-EDIC / EBSI** — `EBSI_Europeum/arXiv_2212.03218_Kasimatis_EU_Governance_EBSI_GLASS.pdf`, `arXiv_2210.02987_Jacobino_TrustVault_EBSI_Privacy_Wallet.pdf`, `arXiv_2512.23383_Yildiz_interID_SSI_Verifier_EBSI_OID4VP.pdf`.
5. **Ethereum Standards (ERCs)** — `ERC-1056_Ethereum_Lightweight_Identity_DID.md` (`EthereumDIDRegistry.sol`), `ERC-1271_Standard_Signature_Validation_Contracts.md`, `ERC-4361_Sign_In_With_Ethereum.md`, `ERC-5192_Minimal_Soulbound_NFTs.md`.
6. **Các bài báo khoa học về Smart Contract Access Control & Bảo mật** — `arXiv_1802.04410`, `arXiv_1903.07009`, `arXiv_2003.07495`, `arXiv_2006.04384`, `arXiv_2009.02933`, `arXiv_2403.06838`, `arXiv_2510.21124` và `NuCypher_Umbral_Threshold_PRE_Whitepaper.pdf`.
