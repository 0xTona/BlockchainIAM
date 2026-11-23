# DANH MỤC TÀI LIỆU NGHIÊN CỨU: HỆ THỐNG QUẢN LÝ DANH TÍNH & KIỂM SOÁT TRUY CẬP TRUYỀN THỐNG

Thư mục này chứa các tài liệu tiêu chuẩn quốc tế (NIST, IETF RFC, OASIS), các bài báo khoa học kinh điển và khảo sát hiện đại phục vụ nghiên cứu **Nhiệm vụ 1 - Đề tài 5: "Ứng dụng Blockchain và Smart Contract trong quản lý danh tính và kiểm soát truy cập"**.

---

## 1. Tài liệu nền tảng môn học
* **`DBSec_AccessControl.docx`** (33 KB)
  * **Nội dung:** Bài giảng/Tài liệu nội bộ về bảo mật cơ sở dữ liệu và kiểm soát truy cập.
  * **Chủ đề chính:** Tổng quan Access Control, xác thực & ủy quyền, các mô hình DAC, MAC, RBAC, ABAC, BGAC (Break-Glass), RuBAC, giao thức xác thực mật khẩu/khóa công khai và sơ đồ chia sẻ bí mật ngưỡng (k, n).

---

## 2. Tiêu chuẩn Viện Tiêu chuẩn và Công nghệ Quốc gia Hoa Kỳ (NIST)
* **`NIST.SP.800-162_ABAC.pdf`** (1.86 MB)
  * **Tiêu đề:** *Guide to Attribute Based Access Control (ABAC) Definition and Considerations*
  * **Tác giả:** Vincent C. Hu, David Ferraiolo, Rick Kuhn, et al.
  * **Giá trị nghiên cứu:** Tiêu chuẩn liên bang định nghĩa toàn diện về kiến trúc ABAC, các thành phần thực thể (Subject, Object, Action, Environment), quy trình đánh giá chính sách và các cân nhắc triển khai trong doanh nghiệp.
* **`NIST.SP.800-63-3_Digital_Identity_Guidelines.pdf`** (1.60 MB)
  * **Tiêu đề:** *NIST Special Publication 800-63-3: Digital Identity Guidelines*
  * **Tác giả:** Paul A. Grassi, Michael E. Garcia, James L. Fenton.
  * **Giá trị nghiên cứu:** Cẩm nang tiêu chuẩn về định danh số, mô hình phân cấp độ tin cậy danh tính (IAL, AAL, FAL), vòng đời tài khoản số và các nguyên tắc bảo mật thông tin định danh.
* **`NIST.SP.800-63b_Authentication_Lifecycle.pdf`** (1.48 MB)
  * **Tiêu đề:** *NIST SP 800-63B: Digital Identity Guidelines - Authentication and Lifecycle Management*
  * **Giá trị nghiên cứu:** Đi sâu vào kỹ thuật xác thực, quản lý mật khẩu, khóa bí mật, token xác thực, bảo vệ phiên (session management) và thu hồi/hủy kích hoạt danh tính.
* **`NIST.SP.800-95_Secure_Web_Services_SAML_XACML.pdf`** (1.22 MB)
  * **Tiêu đề:** *Guide to Secure Web Services*
  * **Giá trị nghiên cứu:** Tiêu chuẩn bảo mật dịch vụ Web truyền thống, phân tích kiến trúc SAML (Security Assertion Markup Language) cho liên kết danh tính (Federation) và XACML cho kiểm soát truy cập phân tán.

---

## 3. Bài báo khoa học & Tiêu chuẩn Quốc tế Kinh điển
* **`Sandhu_1996_RBAC_Models.pdf`** (378 KB)
  * **Tiêu đề:** *Role-Based Access Control Models* (IEEE Computer, Vol. 29, No. 2, 1996)
  * **Tác giả:** Ravi S. Sandhu, Edward J. Coyne, Hal L. Feinstein, Charles E. Youman.
  * **Giá trị nghiên cứu:** Bài báo nền tảng khai sinh dòng mô hình RBAC96 ($RBAC_0, RBAC_1, RBAC_2, RBAC_3$), phân tích phân cấp vai trò (Hierarchies) và phân tách trách nhiệm (Separation of Duties).
* **`OASIS_XACML_v3.0_Core_Specification.pdf`** (1.95 MB)
  * **Tiêu đề:** *eXtensible Access Control Markup Language (XACML) Version 3.0*
  * **Tổ chức:** OASIS Standard.
  * **Giá trị nghiên cứu:** Chuẩn đặc tả cấu trúc ngôn ngữ chính sách và mô hình kiến trúc tham chiếu kinh điển gồm: PEP (Policy Enforcement Point), PDP (Policy Decision Point), PAP (Policy Administration Point), PIP (Policy Information Point).
* **`OASIS_SAML_v2.0_Core_Specification.pdf`** (630 KB)
  * **Tiêu đề:** *Assertions and Protocols for the OASIS Security Assertion Markup Language (SAML) V2.0*
  * **Tổ chức:** OASIS Standard.
  * **Giá trị nghiên cứu:** Đặc tả chính thức của SAML 2.0 — nền tảng định danh liên kết (Federated Identity / Enterprise Web SSO), quy định cấu trúc SAML Assertions (Authentication, Attribute, Authorization Decision) và các giao thức trao đổi tin cậy giữa IdP và SP.

---

## 4. Các Chuẩn RFC của Internet Engineering Task Force (IETF)
### Quản lý Danh tính & Dịch vụ Thư mục Tập trung
* **`RFC4120_Kerberos_v5.txt`** (340 KB)
  * **Tiêu đề:** *The Kerberos Network Authentication Service (v5)*
  * **Giá trị nghiên cứu:** Đặc tả chi tiết cơ chế xác thực dựa trên vé (Ticket-based), trung tâm phân phối khóa KDC (AS + TGS), giao thức cốt lõi của Microsoft Active Directory.
* **`RFC4511_LDAP_v3.txt`** (150 KB)
  * **Tiêu đề:** *Lightweight Directory Access Protocol (LDAP): The Protocol*
  * **Giá trị nghiên cứu:** Chuẩn giao thức truy vấn và quản lý cấu trúc cây thư mục danh tính người dùng trong mạng doanh nghiệp.
* **`RFC2865_RADIUS.txt`** (146 KB)
  * **Tiêu đề:** *Remote Authentication Dial In User Service (RADIUS)*
  * **Giá trị nghiên cứu:** Chuẩn giao thức AAA (Authentication, Authorization, Accounting) trong hạ tầng truy cập mạng.
* **`RFC7617_HTTP_Basic_Authentication.txt`** (30 KB)
  * **Tiêu đề:** *The 'Basic' HTTP Authentication Scheme*
  * **Giá trị nghiên cứu:** Cơ chế xác thực truyền thống cấp thấp trên nền Web.

### Hạ tầng Khóa công khai & Thu hồi Chứng thư
* **`RFC5280_X509_PKI_and_CRL.txt`** (352 KB)
  * **Tiêu đề:** *Internet X.509 Public Key Infrastructure Certificate and Certificate Revocation List (CRL) Profile*
  * **Giá trị nghiên cứu:** Kiến trúc PKI phân cấp truyền thống, cấu trúc chứng thư X.509, Root CA, Intermediate CA, và các hạn chế của danh sách thu hồi chứng thư (CRL / OCSP).

### Quản lý Danh tính Liên kết, Phân quyền Ủy thác & Token
* **`RFC6749_OAuth2.0_Framework.txt`** (163 KB)
  * **Tiêu đề:** *The OAuth 2.0 Authorization Framework*
  * **Giá trị nghiên cứu:** Khung phân quyền ủy thác (Delegated Authorization), tách biệt Client, Resource Owner, Resource Server và Authorization Server.
* **`RFC6750_OAuth2.0_Bearer_Token.txt`** (38 KB)
  * **Tiêu đề:** *The OAuth 2.0 Authorization Framework: Bearer Token Usage*
  * **Giá trị nghiên cứu:** Quy chuẩn sử dụng Bearer Token và các rủi ro bảo mật liên quan đến mất cắp token.
* **`RFC7519_JSON_Web_Token_JWT.txt`** (63 KB) & **`RFC7515_JSON_Web_Signature_JWS.txt`** (131 KB)
  * **Tiêu đề:** *JSON Web Token (JWT) & JSON Web Signature (JWS)*
  * **Giá trị nghiên cứu:** Định dạng token tự chứa (self-contained token) phổ biến trong kiến trúc Web hiện đại, phân tích điểm yếu trong thu hồi token vô trạng thái.
* **`RFC7644_SCIM_Protocol.txt`** (170 KB)
  * **Tiêu đề:** *System for Cross-domain Identity Management: Protocol*
  * **Giá trị nghiên cứu:** Giao thức chuẩn hóa cấp phát (provisioning) và hủy tài khoản (deprovisioning) liên miền giữa IdP và SP.

---

## 5. Các Báo cáo Khảo sát So sánh Hiện đại (arXiv)
* **`arXiv_1908.08503_Blockchain_Access_Control_State_of_Art_Challenges.pdf`** (493 KB)
  * **Tiêu đề:** *Blockchain based access control systems: State of the art and challenges*
  * **Tác giả:** Sara Rouhani, Ralph Deters (ACM / Web Intelligence).
  * **Giá trị nghiên cứu:** Phân tích trực diện các vấn đề cốt lõi của Access Control truyền thống (SPoF, bên thứ ba trung gian, thiếu minh bạch, rò rỉ quyền riêng tư, ma sát quản trị đa miền) và cách Blockchain / Smart Contract khắc phục.
* **`arXiv_2301.00444_Comprehensive_Classification_Identity_Management.pdf`** (517 KB)
  * **Tiêu đề:** *IMC: A Classification of Identity Management Approaches*
  * **Tác giả:** Daniela Pöhn, Wolfgang Hommel (Research Institute CODE).
  * **Giá trị nghiên cứu:** Phân loại toàn diện các mô hình IdM: Isolated -> Centralized -> Federated -> Decentralized / User-Centric (SSI, DID), phân tích sự đánh đổi giữa mức độ kiểm soát của người dùng và mức độ tin cậy vào thuộc tính.
