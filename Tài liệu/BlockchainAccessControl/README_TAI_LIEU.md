# DANH MỤC TÀI LIỆU NGHIÊN CỨU: ỨNG DỤNG BLOCKCHAIN & SMART CONTRACT TRONG QUẢN LÝ CHÍNH SÁCH TRUY CẬP

Thư mục này tổng hợp các bài báo khoa học (arXiv / IEEE / ACM), mã nguồn hợp đồng thông minh gốc và đặc tả kỹ thuật của các giao thức tiêu biểu — trọng tâm là cặp kiến trúc IAAA **EUROPEUM-EDIC / EBSI (I + A1)** và **Safe / Gnosis Safe + Zodiac Roles Modifier (A2 + A3)**, cùng các hệ thống đối chiếu (OpenZeppelin, Hats Protocol, Threshold Network / Umbral) và chuẩn Ethereum (ERC/EIP) — phục vụ nghiên cứu **Nhiệm vụ 2 – Đề tài 5: "Ứng dụng Blockchain và Smart Contract trong quản lý danh tính và kiểm soát truy cập"**.

> **Tham chiếu chéo:** Tài liệu khảo sát nền tảng `arXiv_1908.08503_Blockchain_Access_Control_State_of_Art_Challenges.pdf` (Rouhani & Deters, 2019) nằm tại [`../TraditionalSystem/`](../TraditionalSystem/README_TAI_LIEU.md).

---

## 1. Bài báo Khoa học về Kiểm soát Truy cập bằng Blockchain & Smart Contract (arXiv / IEEE / ACM)

* **`arXiv_1802.04410_Zhang_Smart_Contract_Access_Control_IoT.pdf`** (1.45 MB, 11 trang)
  * **Tiêu đề:** *Smart Contract-Based Access Control for the Internet of Things* (IEEE Internet of Things Journal)
  * **Tác giả:** Yuanyu Zhang, Shoji Kasahara, Yulong Shen, Xiaohong Jiang, Jianxiong Wan.
  * **Giá trị nghiên cứu:** Kiến trúc đa hợp đồng gồm **Access Control Contracts (ACCs)**, **Judge Contract (JC)** (đánh giá hành vi bất thường và áp phạt động) và **Register Contract (RC)**, chứng minh bước chuyển từ lưu chính sách thụ động sang thực thi chính sách động trên Ethereum.
* **`arXiv_1903.07009_Guo_Multi_Authority_ABAC_Smart_Contract.pdf`** (850 KB, 6 trang)
  * **Tiêu đề:** *Multi-Authority Attribute-Based Access Control with Smart Contract* (ICBCT 2019)
  * **Tác giả:** Hao Guo, Ehsan Meamari, Chien-Chung Shen (University of Delaware).
  * **Giá trị nghiên cứu:** Giải quyết bài toán xác thực thuộc tính từ nhiều tổ chức độc lập (Multi-Authority ABAC) kết hợp Smart Contract với biểu thức chính sách dạng `AND-gate` hỗ trợ ký tự đại diện (`*`) và mã hóa đối xứng AES cho dữ liệu off-chain.
* **`arXiv_2003.07495_Liu_SMACS_Smart_Contract_Access_Control_Service.pdf`** (581 KB, 12 trang)
  * **Tiêu đề:** *SMACS: Smart Contract Access Control Service*
  * **Tác giả:** Bowen Liu, Siwei Sun, Pawel Szalachowski (SUTD & IIE CAS).
  * **Giá trị nghiên cứu:** Kiến trúc lai tách đánh giá luật truy cập phức tạp (ACRs) ra ngoài chuỗi và cấp **Access Token 86-byte** có chữ ký số (`Super`, `Method`, `Argument` token, hỗ trợ hạn dùng `expire` và dùng một lần `index`) để Smart Contract xác minh chi phí thấp.
* **`arXiv_2006.04384_Rouhani_Distributed_ABAC_Permissioned_Blockchain.pdf`** (1.28 MB, 14 trang)
  * **Tiêu đề:** *Distributed Attribute-Based Access Control System Using a Permissioned Blockchain*
  * **Tác giả:** Sara Rouhani, Rafael Belchior, Rui S. Cruz, Ralph Deters.
  * **Giá trị nghiên cứu:** Ánh xạ tường minh mô hình kiến trúc XACML/NIST (**PEP – PDP – PAP – PIP – Auditing**) lên Blockchain cấp phép (**Hyperledger Fabric**), tổng hợp bảng so sánh toàn diện các hệ thống kiểm soát truy cập trên Blockchain về quyền riêng tư và khả năng mở rộng.
* **`arXiv_2009.02933_Zhang_ABAC_Smart_Cities_Smart_Contract.pdf`** (908 KB, 12 trang)
  * **Tiêu đề:** *Attribute-Based Access Control for Smart Cities: A Smart Contract-Driven Framework*
  * **Tác giả:** Yuanyu Zhang, Mirei Yutaka, Masahiro Sasabe, Shoji Kasahara.
  * **Giá trị nghiên cứu:** Khung ABAC nhiều-nhiều (many-to-many) hoàn chỉnh trên Ethereum với 4 hợp đồng chuyên biệt: **PMC** (Policy Management), **SAMC** (Subject Attribute), **OAMC** (Object Attribute) và **ACC** (Access Control), có đo lường chi phí Gas thực tế.
* **`arXiv_2403.06838_Zhang_ACFIX_RBAC_Smart_Contract_Access_Control_Vulnerabilities.pdf`** (3.63 MB, 21 trang)
  * **Tiêu đề:** *ACFIX: Guiding LLMs with Mined Common RBAC Practices for Context-Aware Repair of Access Control Vulnerabilities in Smart Contracts*
  * **Tác giả:** Lyuye Zhang, Kaixuan Li, Kairan Sun, Daoyuan Wu, Ye Liu, Haoye Tian, Yang Liu.
  * **Giá trị nghiên cứu:** Phân tích thực nghiệm từ **344.251 hợp đồng on-chain** rút ra phân loại **49 cặp role-permission** phổ biến và các nhóm lỗ hổng kiểm soát truy cập nghiêm trọng nhất trong Smart Contract thực tế.
* **`arXiv_2510.21124_Zhang_QAE_BAC_ZKP_Privacy_Blockchain_Access_Control.pdf`** (876 KB, 17 trang)
  * **Tiêu đề:** *QAE-BAC: Achieving Quantifiable Anonymity and Efficiency in Blockchain-Based Access Control with Attribute*
  * **Tác giả:** Jie Zhang, Xiaohong Li, Mengke Zhang, Ruitao Feng, Shanshan Xu, Zhe Hou, Guangdong Bai.
  * **Giá trị nghiên cứu:** Phân tích xung đột cốt lõi giữa tính minh bạch của sổ cái (nguy cơ tái định danh qua phân tích thuộc tính) và hiệu năng so khớp chính sách, đề xuất khung đồng thiết kế ẩn danh định lượng $(r, t)$-Anonymity cùng các hợp đồng `PAC`, `PDC`, `PEC`, `AIC`, `AQC`.

---

## 2. Case Study Trọng tâm (Tầng I + A1): EUROPEUM-EDIC / EBSI (`EBSI_Europeum/`)

Các công trình nghiên cứu khoa học chuyên sâu về hạ tầng Blockchain dịch vụ công Liên minh Châu Âu (**EBSI**, hiện do **EUROPEUM-EDIC** vận hành quản trị), phương thức **`did:ebsi`**, **Verifiable Credentials**, **Trusted Issuers Registry**, **OID4VP** và tuân thủ **eIDAS 2.0 / GDPR**:

* **`EBSI_Europeum/arXiv_2212.03218_Kasimatis_EU_Governance_EBSI_GLASS.pdf`** (1.87 MB, 14 trang)
  * **Tiêu đề:** *Transforming EU Governance: The Digital Integration through EBSI and GLASS*
  * **Tác giả:** Dimitrios Kasimatis, William J. Buchanan, Mwarwan Abubakar, et al. (Edinburgh Napier University & Royal Holloway, University of London).
  * **Giá trị nghiên cứu:** Phân tích kiến trúc tích hợp dịch vụ công xuyên biên giới trên **EBSI** (Hyperledger Besu), mô hình danh tính tự chủ SSI, quản lý chứng chỉ số tuân thủ quy định EU.
* **`EBSI_Europeum/arXiv_2210.02987_Jacobino_TrustVault_EBSI_Privacy_Wallet.pdf`** (2.14 MB, 15 trang)
  * **Tiêu đề:** *TrustVault: A privacy-first data wallet for the European Blockchain Services Infrastructure*
  * **Tác giả:** Sharif Jacobino, Johan Pouwelse (Delft University of Technology).
  * **Giá trị nghiên cứu:** Đi sâu vào thiết kế ví danh tính ưu tiên quyền riêng tư trên **EBSI** (`did:ebsi`, lưu trữ Verifiable Credentials cục bộ off-chain, tránh gom dữ liệu PII vào máy chủ Big Tech).
* **`EBSI_Europeum/arXiv_2512.23383_Yildiz_interID_SSI_Verifier_EBSI_OID4VP.pdf`** (463 KB, 10 trang)
  * **Tiêu đề:** *interID — An Ecosystem-agnostic Verifier Application for Self-sovereign Identity*
  * **Tác giả:** Hakan Yildiz, Axel Küpper (Technische Universität Berlin).
  * **Giá trị nghiên cứu:** Nghiên cứu cơ chế xác minh **Verifiable Presentations** theo chuẩn **OID4VP** giữa các hệ sinh thái SSI (EBSI, EUDI Wallet / eIDAS 2.0), làm rõ cầu nối từ tầng xác thực danh tính (I + A1) sang tầng dịch vụ tiêu thụ quyền.

---

## 3. Case Study Trọng tâm (Tầng A2 + A3): Safe (Gnosis Safe) & Zodiac Roles (`Safe_Gnosis/`)

Mã nguồn hợp đồng thông minh chính thức từ `safe-global/safe-smart-account` và `gnosisguild/zodiac-modifier-roles`:

### Lõi Safe Smart Account (`safe-global/safe-smart-account`)
* **`Safe_Gnosis/Safe.sol`** (30.4 KB) — Hợp đồng lõi quản lý ví thông minh: hàm `setup()`, `execTransaction()`, `checkSignatures()` (hỗ trợ EOA ECDSA, hợp đồng EIP-1271 và hash duyệt trước), `nonce++` chống replay và phát sự kiện kiểm toán `SafeSetup`, `ExecutionSuccess`, `ExecutionFailure`.
* **`Safe_Gnosis/OwnerManager.sol`** (7.3 KB) — Quản lý danh sách chủ sở hữu bằng danh sách liên kết tối ưu $O(1)$ và ngưỡng phê duyệt $M$-of-$N$ (`addOwnerWithThreshold`, `removeOwner`, `swapOwner`, `changeThreshold`).
* **`Safe_Gnosis/ModuleManager.sol`** (12.9 KB) — Quản lý các Module được phép thực thi giao dịch thay mặt Safe (`enableModule`, `disableModule`, `execTransactionFromModule`).
* **`Safe_Gnosis/GuardManager.sol`** (3.9 KB) — Khai báo giao diện `ITransactionGuard` (`checkTransaction` tiền kiểm & `checkAfterExecution` hậu kiểm) và hàm `setGuard` quản lý chính sách chặn giao dịch vi phạm.

### Tầng Chính sách Truy cập Mịn — Zodiac Roles Modifier (`gnosisguild/zodiac-modifier-roles`)
* **`Safe_Gnosis/Zodiac_Roles.sol`** (7.3 KB) — Cổng thực thi theo vai trò gắn với Safe Avatar (`execTransactionWithRole`, `execTransactionWithSignature` hỗ trợ chữ ký EIP-712 kèm `salt` chống replay), thực hiện chuỗi 3 bước `_authenticate` $\rightarrow$ `_authorize` $\rightarrow$ `_persist`.
* **`Safe_Gnosis/Zodiac_Authorization.sol`** (6.6 KB) — Động cơ đánh giá chính sách on-chain: giải gói giao dịch gộp (`ITransactionUnwrapper` cho `MultiSend`), phân giải phạm vi (`Clearance`: `Target`/`Function`/`Global`), kiểm tra cờ thao tác (`Send` ETH, `DelegateCall`) và đánh giá cây điều kiện tham số (`ConditionEvaluator`) + hạn mức (`Consumption[]`).
* **`Safe_Gnosis/Zodiac_Membership.sol`** (3.4 KB) & **`Safe_Gnosis/Zodiac_RoleTx.sol`** (1.8 KB) & **`Safe_Gnosis/Zodiac_Roles_README.md`** (0.8 KB) — Quản lý thành viên vai trò và cấu trúc EIP-712 `RoleTx`.

---

## 4. Các Giao thức & Thư viện Kiểm soát Truy cập Thực tế Đối chiếu

* **OpenZeppelin Contracts v5.x:**
  * **`OpenZeppelin_AccessControl.sol`** (7.0 KB) — Chuẩn RBAC cục bộ phổ biến nhất trên EVM (`bytes32` role, `adminRole`, `grantRole`, `revokeRole`, `renounceRole`).
  * **`OpenZeppelin_AccessManager.sol`** (31.8 KB) & **`OpenZeppelin_AccessManaged.sol`** (5.0 KB) — Kiến trúc trạm điều phối chính sách tập trung đa hợp đồng (`(target, selector) -> uint64 roleId`, **Grant Delay**, **Execution Delay / Timelock**, **Guardian**, **Circuit Breaker `setTargetClosed`**).
* **Hats Protocol:**
  * **`HatsProtocol_Hats.sol`** (62.5 KB) & **`HatsProtocol_HatsAccessControl.sol`** (7.8 KB) — Cây vai trò phân cấp ERC-1155 không chuyển nhượng tích hợp **Eligibility Module** (tự động thu hồi khi mất điều kiện) và **Toggle Module**.
* **Threshold Network / NuCypher (TACo):**
  * **`NuCypher_Umbral_Threshold_PRE_Whitepaper.pdf`** (454 KB, 8 trang) — David Núñez, *Umbral: A Threshold Proxy Re-Encryption Scheme* — nền tảng mật mã **Threshold Proxy Re-Encryption (PRE)** (KEM/DEM: `kFrag` $\rightarrow$ `cFrag`, $t$-of-$N$) cho chia sẻ dữ liệu mã hóa off-chain.

---

## 5. Các Chuẩn Ethereum (ERC/EIP) về Danh tính, Xác thực & Chứng chỉ On-chain

* **`ERC-1056_Ethereum_Lightweight_Identity_DID.md`** (9.5 KB) & **`ERC-1056_EthereumDIDRegistry.sol`** (5.9 KB) — Chuẩn `did:ethr` nhẹ (tạo danh tính 0 gas, ủy quyền có thời hạn `addDelegate`/`validity`, quản lý thuộc tính `setAttribute`).
* **`ERC-1271_Standard_Signature_Validation_Contracts.md`** (7.5 KB) — Chuẩn xác thực chữ ký cho tài khoản hợp đồng thông minh (`isValidSignature(bytes32 hash, bytes signature)`), nền tảng xác thực của Safe và Zodiac Roles.
* **`ERC-4361_Sign_In_With_Ethereum.md`** (26.7 KB) — Chuẩn **SIWE** xác thực tài khoản Ethereum với dịch vụ ngoài chuỗi bằng thông điệp cấu trúc ABNF (`domain`, `nonce`, `expiration-time`, `resources`).
* **`ERC-5192_Minimal_Soulbound_NFTs.md`** (3.4 KB) — Chuẩn **Soulbound Token (SBT)** (`locked(uint256 tokenId)`) khóa chuyển nhượng chứng chỉ/vai trò on-chain.
