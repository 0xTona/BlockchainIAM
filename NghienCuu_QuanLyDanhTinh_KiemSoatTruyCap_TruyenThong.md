# PHÂN TÍCH HỆ THỐNG IAM TRUYỀN THỐNG THEO MÔ HÌNH IAAA VÀ BƯỚC CHUYỂN SANG BLOCKCHAIN

> **Đề tài 5:** *Ứng dụng Blockchain và Smart Contract trong quản lý danh tính và kiểm soát truy cập.*  
> **Cách tiếp cận:** Thay vì tách rời rời rạc giữa "Quản lý danh tính" và "Kiểm soát truy cập", toàn bộ hệ thống IAM truyền thống được bóc tách theo đúng 4 mắt xích tuần tự của mô hình **IAAA (Identification – Authentication – Authorization – Accounting/Auditing)**. Ở mỗi mắt xích, tài liệu làm rõ: *(1) Cơ chế truyền thống $\rightarrow$ (2) Điểm gãy cố hữu $\rightarrow$ (3) Vai trò của Blockchain & Smart Contract*.  
> **Kho tài liệu gốc:** [`Tài liệu/TraditionalSystem/`](./Tài%20liệu/TraditionalSystem/README_TAI_LIEU.md)

---

## 0. BỨC TRANH TỔNG THỂ: TRỤC IAAA TỪ TRUYỀN THỐNG ĐẾN BLOCKCHAIN

Mọi yêu cầu truy cập tài nguyên số đều phải đi qua 4 cổng kiểm soát tuần tự của chuỗi **IAAA**. Trong hệ thống truyền thống, cả 4 cổng này đều tựa lưng vào **một Bên thứ ba Tập trung (Trusted Third Party — TTP)** như Active Directory, CA, IdP hay máy chủ CSDL nội bộ:

```mermaid
flowchart LR
    subgraph Trad["IAM Truyền thống (Tập trung / TTP)"]
        direction TB
        I1["I — Identification\nUsername, DN, X.509 do tổ chức cấp"] --> A1["A1 — Authentication\nPassword, Kerberos, OIDC/SAML, PKI CA"]
        A1 --> A2["A2 — Authorization\nDAC / MAC / RBAC / ABAC (PDP tập trung)"]
        A2 --> A3["A3 — Accounting / Audit\nCSDL Log / SIEM do Admin kiểm soát"]
    end

    subgraph BC["IAM trên Blockchain & Smart Contract"]
        direction TB
        BI["I — Identification\nDID & Địa chỉ mật mã tự chủ (SSI)"] --> BA1["A1 — Authentication\nChữ ký số, Verifiable Credentials, On-chain Revocation"]
        BA1 --> BA2["A2 — Authorization\nSmart Contract làm PDP/PAP phi tập trung (RBAC/ABAC)"]
        BA2 --> BA3["A3 — Accounting / Audit\nSổ cái bất biến & On-chain Events"]
    end

    I1 -.->|"Xóa lệ thuộc tổ chức cấp phát"| BI
    A1 -.->|"Xóa SPoF, Honeypot & trễ thu hồi"| BA1
    A2 -.->|"Xóa PDP hộp đen & ma sát đa miền"| BA2
    A3 -.->|"Chống Admin sửa/xóa nhật ký"| BA3
```

---

## 1. CHỮ I — IDENTIFICATION (NHẬN DIỆN): *"BẠN TUYÊN BỐ MÌNH LÀ AI?"*

### 1.1. Cách Hệ thống Truyền thống Vận hành
Mỗi thực thể cần một mã định danh (Identifier) để hệ thống phân biệt. Qua lịch sử, mô hình cấp phát định danh tiến hóa theo 3 giai đoạn (Pöhn & Hommel, `arXiv:2301.00444`):
* **Cô lập (Isolated / Siloed):** Mỗi ứng dụng tự cấp một `username`/`email` trong bảng `Users` riêng.
* **Tập trung (Centralized):** Tổ chức quản lý tập trung định danh trong cây thư mục (ví dụ **Active Directory / LDAP — RFC 4511** với Distinguished Name).
* **Liên kết (Federated — FIM) & PKI (RFC 5280):** Dùng chung một định danh do **IdP** (Google, Microsoft, Okta) hoặc **Certificate Authority (CA)** cấp phát và bảo chứng qua nhiều dịch vụ (SP).

### 1.2. Bài toán & Điểm gãy ở tầng Identification
* **Người dùng không sở hữu danh tính (Lack of Sovereignty):** Định danh thực chất là tài sản "thuê mượn" từ doanh nghiệp hoặc Big Tech IdP. Nếu IdP khóa tài khoản hoặc ngừng hoạt động, người dùng mất trắng danh tính ở mọi dịch vụ liên kết (*Vendor Lock-in / De-platforming*).
* **Phân mảnh và trùng lặp (Identity Sprawl):** Không có một không gian định danh thống nhất xuyên tổ chức; nhân sự nghỉ việc dễ để lại *tài khoản mồ côi (Orphaned Accounts)* rải rác ở nhiều hệ thống.
* **Tập trung dữ liệu định danh (Data Honeypots):** Hàng triệu hồ sơ PII gom vào một kho tập trung trở thành mục tiêu tấn công sinh lời cao nhất.

### 1.3. Đi vào Blockchain ở tầng Identification
* **DID (Decentralized Identifier — chuẩn W3C) & Địa chỉ mật mã:** Thực thể tự tạo cặp khóa công khai/bí mật để sinh ra mã định danh toàn cầu duy nhất mà **không cần xin phép bất kỳ IdP hay CA nào** (mô hình *Self-Sovereign Identity — SSI*).
* Blockchain đóng vai trò như một **thư mục phân giải công khai (Verifiable Data Registry)** ánh xạ `DID -> Public Key / DID Document`, không thuộc sở hữu của riêng tổ chức nào.

---

## 2. CHỮ A THỨ NHẤT — AUTHENTICATION (XÁC THỰC): *"CHỨNG MINH BẠN ĐÚNG LÀ NGƯỜI ĐÓ?"*

### 2.1. Cách Hệ thống Truyền thống Vận hành
Theo **NIST SP 800-63-3 / 800-63B**, xác thực truyền thống dựa trên 3 cơ chế kiến trúc tiêu biểu:
1. **Xác thực dựa trên bí mật chia sẻ / mật khẩu:** So khớp hash mật khẩu cục bộ (dễ bị *Credential Stuffing* do người dùng tái sử dụng mật khẩu).
2. **Xác thực bằng Vé & Token qua bên thứ ba (Kerberos — RFC 4120; SAML 2.0; OAuth 2.0 / OIDC — RFC 6749, 7519):**
   * *Nội bộ:* **KDC** (Kerberos) nắm khóa bí mật của mọi user/service để phát hành vé TGT/Service Ticket.
   * *Liên miền (Web SSO):* **IdP** xác thực người dùng rồi ký phát *SAML Assertion* hoặc *ID Token (JWT)* để ứng dụng (SP) tin tưởng.
3. **Xác thực bằng Chứng thư số PKI phân cấp (X.509 — RFC 5280):** Tin vào chữ ký của chuỗi **Root CA $\rightarrow$ Intermediate CA** gắn Public Key với danh tính, kiểm tra thu hồi qua **CRL** hoặc **OCSP**.

### 2.2. Bài toán & Điểm gãy ở tầng Authentication
* **Điểm lỗi đơn lẻ & Sụp đổ niềm tin tập trung (SPoF):** KDC/IdP sập khiến toàn hệ thống không thể đăng nhập. Nguy hiểm hơn, lộ khóa chủ tạo ra thảm họa toàn diện — ví dụ lộ hash `krbtgt` trong Active Directory cho phép đúc **Golden Ticket** giả mạo mọi tài khoản; bị hack một Root CA (như vụ **DigiNotar 2011**) cho phép ký chứng thư giả cho bất kỳ tên miền nào.
* **Xâm phạm quyền riêng tư xuyên miền (*Phone-home / Cross-site Tracking*):** Mỗi lần người dùng đăng nhập qua IdP hoặc trình duyệt hỏi máy chủ OCSP, bên thứ ba biết chính xác người dùng truy cập dịch vụ nào và lúc mấy giờ.
* **Nghịch lý Thu hồi (The Revocation Dilemma):**
  * *Session tập trung (Stateful):* Thu hồi tức thì nhưng tạo SPoF và nghẽn tải.
  * *Token tự chứa (Stateless JWT / Kerberos Ticket):* **Không thể thu hồi trước thời điểm hết hạn (`exp`)** trừ khi dựng lại Blacklist tập trung (phá vỡ bản chất Stateless).
  * *PKI (CRL / OCSP):* CRL có độ trễ cập nhật dài (cửa sổ khai thác); OCSP dễ bị kẻ tấn công MITM vô hiệu hóa nếu trình duyệt chạy cơ chế *Soft-fail*.

### 2.3. Đi vào Blockchain ở tầng Authentication
* **Xác thực không mật khẩu bằng Chữ ký số (Cryptographic Challenge-Response):** Thay vì gửi mật khẩu hay gọi về IdP trung gian, người dùng ký trực tiếp một *nonce* bằng Private Key gắn với DID/ví của mình; hệ thống xác minh bằng Public Key phân giải từ Blockchain.
* **Verifiable Credentials (VC) & On-chain Revocation Registry:** Tổ chức phát hành (Issuer — ví dụ trường đại học, bệnh viện, cơ quan nhà nước) ký cấp chứng chỉ thuộc tính cho người dùng giữ cục bộ trong ví (không cần gọi lại Issuer mỗi lần đăng nhập $\rightarrow$ hết *Phone-home*). Khi cần thu hồi chứng chỉ hoặc khóa bị lộ, trạng thái thu hồi được cập nhật trực tiếp lên **Smart Contract Revocation Registry**, đồng bộ tức thì toàn mạng sau khi khối được xác nhận mà không có độ trễ CRL.

---

## 3. CHỮ A THỨ HAI — AUTHORIZATION (ỦY QUYỀN / KIỂM SOÁT TRUY CẬP): *"BẠN ĐƯỢC PHÉP LÀM GÌ?"*

### 3.1. Các Mô hình Ủy quyền Truyền thống Cốt lõi

Sau khi xác thực danh tính, bộ giám sát tham chiếu (*Reference Monitor*) quyết định cho phép (`Permit`) hay từ chối (`Deny`) thao tác $A$ của chủ thể $S$ lên tài nguyên $O$ dựa trên 4 mô hình chính:

| Mô hình | Nguyên lý quyết định | Điểm mạnh chính | Điểm yếu cố hữu |
| :--- | :--- | :--- | :--- |
| **DAC** *(Tùy ý — ACL / Capability)* | Chủ sở hữu tài nguyên tự định đoạt quyền (Ma trận Lampson $M[S,O]$). | Linh hoạt, đơn giản (POSIX `rwx`, NTFS). | Bất lực trước **Trojan Horse** (mã độc mượn quyền user tuồn dữ liệu); không kiểm soát được việc sao chép lại. |
| **MAC** *(Bắt buộc — Bell-LaPadula / Biba)* | Chính sách hệ thống áp đặt cứng theo nhãn bảo mật & Clearance (*No Read Up / No Write Down* cho bí mật; *No Read Down / No Write Up* cho toàn vẹn). | Chặn luồng rò rỉ dữ liệu ở mức hệ thống cực mạnh. | Quá cứng nhắc, tốn chi phí gán nhãn và bảo trì; không hợp môi trường kinh doanh/đa tổ chức. |
| **RBAC** *(Vai trò — Sandhu RBAC96 / NIST)* | Tách `User` khỏi `Permission` qua **Role** ($U \leftrightarrow R \leftrightarrow P$), hỗ trợ **Phân cấp (Hierarchy)** và **Phân tách trách nhiệm (Static/Dynamic SoD)** qua Session. | Dễ kiểm toán (*"Ai vào được X?"*), khớp cơ cấu tổ chức, giảm chi phí quản trị. | **Bùng nổ vai trò (Role Explosion)** khi cần phân quyền mịn theo ngữ cảnh; **Privilege Creep** (tích tụ đặc quyền thừa). |
| **ABAC** *(Thuộc tính — NIST SP 800-162 / XACML)* | Đánh giá biểu thức logic trên 4 nhóm thuộc tính: **Subject, Object, Action, Environment** tách biệt qua kiến trúc **PEP – PDP – PAP – PIP**. | Phân quyền siêu mịn, thích ứng ngữ cảnh động (thời gian, vị trí, trạng thái). | Độ trễ đánh giá cao (truy vấn nhiều PIP); khó kiểm toán trước (*Before-the-fact audit*); phụ thuộc độ tươi dữ liệu PIP. |

Hai mô hình **RBAC** và **ABAC (kiến trúc PEP–PDP–PAP–PIP)** là tiền đề thiết kế quan trọng nhất cho Đề tài 5:

```mermaid
flowchart LR
    U["Subject"] -->|"1. Request"| PEP["PEP\n(Điểm thực thi)"]
    PEP -->|"2. Query"| PDP["PDP\n(Bộ quyết định chính sách)"]
    PDP -->|"3. Đọc chính sách"| PAP["PAP\n(Kho chính sách RBAC/ABAC)"]
    PDP -->|"4. Lấy thuộc tính"| PIP["PIP\n(Nguồn dữ liệu thuộc tính)"]
    PDP -->|"5. Permit / Deny"| PEP
    PEP -->|"6. Allow / Block"| R["Resource"]
```

### 3.2. Bài toán & Điểm gãy ở tầng Authorization
* **PDP & PAP là "hộp đen" tập trung:** Chính sách phân quyền nằm trong CSDL của một đơn vị quản trị duy nhất. Trong bối cảnh hợp tác **đa tổ chức (Multi-administrative Domains)** (ví dụ chia sẻ bệnh án giữa nhiều bệnh viện, chuỗi cung ứng, liên minh đám mây — `arXiv:1908.08503`), không bên nào muốn giao quyền phán quyết truy cập cho một đối thủ hoặc bên trung gian đơn lẻ.
* **Lỗ hổng đặc quyền Quản trị viên (God-mode Admin):** Quản trị viên hệ thống có thể tự ý chỉnh sửa luật trong PAP hoặc gán vai trò ngầm mà các bên liên quan không hay biết, vi phạm tiên đề *Tamperproof* và *Verifiable* của Reference Monitor.
* **Thiếu đồng bộ thu hồi quyền trên hệ thống phân tán:** Khi quyền của một chủ thể bị thu hồi tại trung tâm, các dịch vụ vệ tinh dùng bộ nhớ đệm (cache) vẫn có thể tiếp tục cho phép truy cập trái phép trong một khoảng thời gian.

### 3.3. Đi vào Blockchain ở tầng Authorization
* **Smart Contract = PDP + PAP Phi tập trung, Minh bạch & Tất định (Deterministic):**
  * Thay vì cất tập luật RBAC/ABAC trong máy chủ đóng kín, **chính sách phân quyền (vai trò, ràng buộc SoD, quy tắc thuộc tính, danh sách quyền)** được mã hóa trực tiếp vào Smart Contract.
  * Trước khi một thao tác được phép thực hiện, hệ thống (hoặc chính hàm nghiệp vụ on-chain) bắt buộc gọi hàm kiểm tra quyền trong Smart Contract (ví dụ `hasRole` / `checkAccess`). Vì mọi nút mạng cùng xác thực việc thực thi mã nguồn công khai, **không một cá nhân hay quản trị viên nào có thể bẻ cong kết quả kiểm tra quyền**.
  * Quy trình **cấp quyền (`grantAccess`) và thu hồi quyền (`revokeAccess`)** chịu sự ràng buộc cứng của mã hợp đồng (có thể áp dụng đa chữ ký Multi-sig / phân tách trách nhiệm SoD), có hiệu lực đồng bộ toàn mạng ngay khi giao dịch hoàn tất.

---

## 4. CHỮ A THỨ BA — ACCOUNTING / AUDITING (KÊ KHAI & KIỂM TOÁN): *"AI ĐÃ LÀM GÌ VÀ KHI NÀO?"*

### 4.1. Cách Hệ thống Truyền thống Vận hành
Mọi sự kiện đăng nhập, thay đổi vai trò, cấp/thu hồi quyền và truy cập tài nguyên được ghi vào bảng log trong CSDL quan hệ, file nhật ký hệ điều hành hoặc đẩy về máy chủ **SIEM** tập trung do đội ngũ IT/Security nội bộ quản lý.

### 4.2. Bài toán & Điểm gãy ở tầng Accounting / Auditing
* **Nghịch lý *"Ai canh gác người canh gác?"* (Audit Log Tampering):** Quản trị viên nội bộ có ý đồ xấu hoặc tin tặc leo thang lên quyền Root/DBA hoàn toàn có thể **sửa đổi, cắt xén hoặc xóa sạch nhật ký** sau khi tự cấp quyền trái phép và đánh cắp dữ liệu.
* **Thiếu tính Không thể chối bỏ độc lập (Independent Non-repudiation):** Khi xảy ra tranh chấp giữa các bên (ví dụ bệnh nhân nghi ngờ bệnh viện chia sẻ dữ liệu trái phép, hoặc đối tác tranh cãi về thời điểm thu hồi quyền), bản log do một phía tự xuất từ CSDL nội bộ rất khó làm bằng chứng đáng tin cậy tuyệt đối.

### 4.3. Đi vào Blockchain ở tầng Accounting / Auditing
* **Nhật ký bất biến (Immutable Audit Trail):** Mọi giao dịch **cấp quyền, thu hồi quyền, thay đổi chính sách và truy cập trọng yếu** trên Smart Contract đều tự động phát ra sự kiện (`Events`) và lưu dấu vết vĩnh viễn trên chuỗi khối kèm **chữ ký số người thực hiện** và **dấu thời gian (block timestamp)**.
* Không ai — kể cả người triển khai hệ thống ban đầu — có thể âm thầm xóa hay sửa ngược lịch sử thay đổi quyền trong quá khứ, đảm bảo **khả năng kiểm toán minh bạch và không thể chối bỏ độc lập**.

---

## 5. TỔNG HỢP: ÁNH XẠ IAAA $\rightarrow$ BLOCKCHAIN & CÁC THÁCH THỨC MỚI CỦA ĐỀ TÀI

Đưa IAAA lên Blockchain và Smart Contract giải quyết trực diện các điểm gãy tập trung, nhưng đồng thời **làm nảy sinh 4 bài toán đánh đổi cốt lõi** (chính là trọng tâm phân tích ở Mục 5 trong [Yêu cầu.txt](./Yêu%20cầu.txt)):

| Tầng IAAA | Điểm gãy Truyền thống | Giải pháp Blockchain & Smart Contract | Thách thức mới cần giải quyết (Mục 5 Đề tài) |
| :--- | :--- | :--- | :--- |
| **I — Identification** | Lệ thuộc IdP/CA, mất quyền tự chủ, Data Honeypots | **DID / SSI** — người dùng tự chủ định danh & khóa mật mã | **Quản lý khóa (Key Management):** Mất Private Key = mất vĩnh viễn danh tính nếu thiếu cơ chế khôi phục (Social Recovery / MPC). |
| **A1 — Authentication** | SPoF (KDC/IdP/CA), Tracking xuyên miền, nghịch lý thu hồi (JWT/CRL) | Chữ ký số không mật khẩu, **Verifiable Credentials**, **On-chain Revocation Registry** | **Quyền riêng tư (Privacy):** Dữ liệu/giao dịch trên Public Chain công khai dễ bị liên kết định danh (*Linkability*) $\rightarrow$ cần thiết kế Off-chain PII / Zero-Knowledge Proofs (ZKP). |
| **A2 — Authorization** | PDP hộp đen, Admin lạm quyền, ma sát đa tổ chức, trễ đồng bộ thu hồi | **Smart Contract** làm PDP/PAP minh bạch (RBAC/ABAC on-chain), cấp/thu hồi tự động | **Chi phí giao dịch (Gas Fee):** Ghi/cập nhật chính sách & kiểm tra trạng thái on-chain tốn phí; rủi ro lỗ hổng bảo mật trong chính mã Smart Contract. |
| **A3 — Accounting** | Admin sửa/xóa Audit Log, thiếu bằng chứng độc lập khi tranh chấp | **Sổ cái bất biến & Smart Contract Events** ghi nhận vĩnh viễn lịch sử quyền | **Khả năng mở rộng (Scalability) & Lưu trữ:** Giới hạn TPS, độ trễ xác nhận khối (Block time), phình to sổ cái và xung đột *"Quyền được lãng quên"* (không thể xóa dữ liệu on-chain). |

> **Định hướng kiến trúc cho các phần tiếp theo (Mục 2–4 Đề tài 5):** Một thiết kế thực tế không đưa toàn bộ dữ liệu lên chuỗi, mà dùng **kiến trúc lai (Hybrid On-chain / Off-chain)** bám sát trục IAAA: **On-chain (Smart Contract)** giữ vai trò nguồn chân lý cho định danh mật mã, chính sách phân quyền (RBAC/ABAC), hàm kiểm tra quyền trước khi thao tác, trạng thái thu hồi và nhật ký sự kiện bất biến; **Off-chain** lưu trữ dữ liệu tài nguyên đã mã hóa và thông tin cá nhân nhạy cảm (PII) nhằm tối ưu quyền riêng tư, chi phí Gas và tốc độ xử lý.  
> **Nghiên cứu tiếp theo (Nhiệm vụ 2):** [`NghienCuu_UngDung_Blockchain_SmartContract_QuanLyChinhSachTruyCap.md`](./NghienCuu_UngDung_Blockchain_SmartContract_QuanLyChinhSachTruyCap.md)

---

## 6. TÀI LIỆU THAM KHẢO CHÍNH

Toàn bộ tài liệu gốc đã lưu tại [`Tài liệu/TraditionalSystem/`](./Tài%20liệu/TraditionalSystem/README_TAI_LIEU.md):

1. `DBSec_AccessControl.docx` — Giáo trình nền tảng Kiểm soát truy cập (IAAA, DAC, MAC, RBAC, ABAC, giao thức xác thực).
2. **NIST SP 800-63-3 & 800-63B** — *Digital Identity Guidelines & Authentication Lifecycle* (tầng **I** & **A1**).
3. **IETF RFC 4120, RFC 4511, RFC 5280, RFC 6749, RFC 7519** & **OASIS SAML 2.0** — Kerberos, LDAP, X.509 PKI/CRL, OAuth 2.0, JWT, SAML (tầng **I** & **A1**).
4. **Sandhu et al. (1996)** — *Role-Based Access Control Models (RBAC96)* & **NIST SP 800-162 / OASIS XACML 3.0** (tầng **A2**).
5. **Pöhn & Hommel (2023)** — *IMC: A Classification of Identity Management Approaches* (`arXiv:2301.00444`).
6. **Rouhani & Deters (2019)** — *Blockchain based access control systems: State of the art and challenges* (`arXiv:1908.08503`).
