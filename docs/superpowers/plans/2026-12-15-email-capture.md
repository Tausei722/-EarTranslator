# メールアドレス登録（Apple サインイン＋メール入力）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** パスワードゲートを廃止し、初回起動時に Apple サインイン（主役）またはメール入力（控えめなリンク）でメールアドレスを登録させる。設定画面にログアウトとアカウント削除を置く。

**Architecture:**
- 端末側のロジックは、ML Kit に依存しないローカル Swift パッケージ `RegistrationKit` に置く。中身は検証、JWT の読み取り、Supabase RPC 呼び出し、状態管理。テストは Mac 上の `swift test` で回す。
- アプリ本体（SwiftUI）は、このパッケージを使う画面だけを持つ。
- サーバーは EigoTaisen と同じ Supabase プロジェクトに表1つと RPC 2つを追加する。アカウント（Supabase Auth）は作らない。

**Tech Stack:** Swift 5.9 / SwiftUI / AuthenticationServices / URLSession / XCTest / Supabase（PostgREST RPC）/ CocoaPods（既存の ML Kit）/ xcodeproj gem（プロジェクトファイル編集）

**Spec:** `docs/superpowers/specs/2026-12-15-email-capture-design.md`

## Global Constraints

- iOS のみ。デプロイターゲットは既存の `IPHONEOS_DEPLOYMENT_TARGET = 18.0` のまま。
- 新しい外部ライブラリは入れない（supabase-swift 不可）。通信は `URLSession`。
- **シミュレーターは使わない**（ユーザー指示）。
  - ロジックの確認は `swift test`（Mac）で行う。
  - アプリの確認は実機向けビルドと、実機 iPhone 15（devicectl ID `8BC6D7A9-AAFE-5420-B28E-1649D2F34F26`）で行う。
- 登録はスキップ可能。翻訳機能は登録しなくても使える。
- Apple サインインで要求するスコープは `.email` のみ。
- Supabase Auth のアカウントは作らない。
- 画面の文言（そのまま使う）:
  - 見出し「最新情報をお届けします」
  - リンク「メールアドレスで登録 ›」
  - ボタン「同意して登録」
  - 同意文「登録するとお知らせ（広告・宣伝を含む）メールの受け取りに同意したものとみなします」
  - 「スキップ」
  - 「ログアウト」
  - 「アカウントを削除」
  - 確認文「登録したメールアドレスを削除します。元に戻せません」
- Supabase:
  - URL `https://xilrpvnierjjuouduqsg.supabase.co`
  - anon キーは `/Users/user/Desktop/rio-eigotaisenn/EigoTaisen/src/db/supabase.ts` の `SUPABASE_ANON_KEY` と同じ値。
- 表名 `translator_emails`、RPC 名 `register_email` / `unregister_email`。
- 実機ビルドの確認コマンド（以下「デバイスビルド」）:
  `xcodebuild -workspace EarTranslator.xcworkspace -scheme EarTranslator -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/claude-502/s/996956582200/scratchpad/dd CODE_SIGNING_ALLOWED=NO build -quiet`
  → 終了コード 0（deployment target の警告は既存のもので無視してよい）。

## Review Focus

1. **2回目以降の Apple 認可**（再インストール・ログアウト後）では `credential.email` が nil になる。`identityToken` の JWT から取れれば登録できること。どちらも無ければ、メール入力欄を開いて案内を出すこと。→ Task 1 `testResolveFallsBackToIdentityToken`, `testResolveReturnsNilWhenBothMissing`
2. **大文字・前後の空白を含むアドレス**は小文字化・トリムされ、同じ人が重複登録しても成功扱いになること。→ Task 1 `testNormalize`, Task 4 SQL の検証 curl
3. **登録時にオフライン**でも翻訳画面へ進めること。次回起動時に再送されること。→ Task 3 `testRegisterOfflineStillRegistersAndRetriesLater`
4. **削除時にオフライン**ならエラーになり、登録状態が残ること（再試行できる）。→ Task 3 `testDeleteAccountFailureKeepsState`
5. **ログアウト後の再登録**で `delete_token` が新しくなり、その端末から削除できること。→ Task 3 `testLogoutThenRegisterUsesNewToken`, Task 4 SQL の検証 curl

---

## File Structure

| ファイル | 役割 |
|---|---|
| `RegistrationKit/Package.swift` | ローカルパッケージ定義（iOS 18 / macOS 14） |
| `RegistrationKit/Sources/RegistrationKit/EmailAddress.swift` | 正規化と形式チェック |
| `RegistrationKit/Sources/RegistrationKit/AppleEmailResolver.swift` | Apple の認可結果からアドレスを取り出す（JWT 読み取り） |
| `RegistrationKit/Sources/RegistrationKit/Registration.swift` | 登録データのモデル |
| `RegistrationKit/Sources/RegistrationKit/RegistrationAPI.swift` | protocol と Supabase 実装 |
| `RegistrationKit/Sources/RegistrationKit/RegistrationStore.swift` | 端末の状態管理（登録・スキップ・ログアウト・削除・再送） |
| `RegistrationKit/Tests/RegistrationKitTests/*.swift` | 上記のテスト |
| `supabase/translator_emails.sql` | 表・RLS・RPC（ユーザーがダッシュボードで実行） |
| `EarTranslator/AppConfig.swift` | Supabase の URL と anon キー |
| `EarTranslator/Registration/RegistrationView.swift` | 登録画面 |
| `EarTranslator/Registration/AccountSection.swift` | 設定画面のアカウント欄 |
| `EarTranslator/EarTranslator.entitlements` | Sign in with Apple |
| `scripts/add_registration_to_xcodeproj.rb` | パッケージ・新ファイル・entitlements をプロジェクトに追加（1回だけ実行） |
| 修正: `EarTranslator/EarTranslatorApp.swift`, `EarTranslator/ContentView.swift`（SettingsView）, `EarTranslator/PrivacyInfo.xcprivacy`, `docs/privacy.html`, `EarTranslator/Info.plist` | |
| 削除: `EarTranslator/PasswordGateView.swift` | |

---

### Task 1: RegistrationKit パッケージ、アドレス正規化、Apple のアドレス取り出し

**Files:**
- Create: `RegistrationKit/Package.swift`, `RegistrationKit/Sources/RegistrationKit/EmailAddress.swift`, `RegistrationKit/Sources/RegistrationKit/AppleEmailResolver.swift`
- Test: `RegistrationKit/Tests/RegistrationKitTests/EmailAddressTests.swift`, `RegistrationKit/Tests/RegistrationKitTests/AppleEmailResolverTests.swift`

**Interfaces:**
- Produces:
  - `public enum EmailAddress { public static func normalize(_ raw: String) -> String; public static func isValid(_ raw: String) -> Bool }`
  - `public enum AppleEmailResolver { public static func resolve(email: String?, identityToken: Data?) -> String?; static func emailClaim(fromJWT jwt: String) -> String? }`

- [ ] **Step 1: パッケージを作る。** `Package.swift` の内容: `swift-tools-version:5.9`、`platforms: [.iOS(.v18), .macOS(.v14)]`、ライブラリ `RegistrationKit`、テストターゲット `RegistrationKitTests`。
- [ ] **Step 2: 失敗するテストを書く**

```swift
// EmailAddressTests
func testNormalize() { XCTAssertEqual(EmailAddress.normalize("  Taro@Example.COM \n"), "taro@example.com") }
func testValid() { XCTAssertTrue(EmailAddress.isValid("a@b.jp")); XCTAssertTrue(EmailAddress.isValid(" A@B.JP ")) }
func testInvalid() { for s in ["", "abc", "a@", "@b.jp", "a@b", "a b@c.jp", String(repeating: "a", count: 250) + "@b.jp"] { XCTAssertFalse(EmailAddress.isValid(s), s) } }

// AppleEmailResolverTests
// jwt(payload:) ヘルパー: header "e30" + "." + base64url(JSON, パディングなし) + "." + "sig"
func testResolvePrefersCredentialEmail() { XCTAssertEqual(AppleEmailResolver.resolve(email: "X@Y.jp", identityToken: jwtData(["email": "other@y.jp"])), "x@y.jp") }
func testResolveFallsBackToIdentityToken() { XCTAssertEqual(AppleEmailResolver.resolve(email: nil, identityToken: jwtData(["email": "abc@privaterelay.appleid.com"])), "abc@privaterelay.appleid.com") }
func testResolveReturnsNilWhenBothMissing() { XCTAssertNil(AppleEmailResolver.resolve(email: nil, identityToken: nil)); XCTAssertNil(AppleEmailResolver.resolve(email: "", identityToken: jwtData(["sub": "1"]))) }
func testEmailClaimHandlesBase64URLWithoutPadding() { /* payload に '-' '_' が出る文字列とパディング不足の長さを含める */ }
func testEmailClaimRejectsGarbage() { XCTAssertNil(AppleEmailResolver.emailClaim(fromJWT: "not-a-jwt")) }
```

- [ ] **Step 3: 失敗を確認。** `cd RegistrationKit && swift test` → コンパイルエラーで FAIL。
- [ ] **Step 4: 実装する。**
  - `isValid`: 正規化後に 254 文字以下、`@` がちょうど1つ、ローカル部とドメイン部が空でない、ドメインに `.` を含む、空白を含まない。ゆるめでよい。
  - `resolve`: 空文字は nil 扱い。結果は `normalize` を通し、`isValid` でなければ nil。
  - `emailClaim`: 2番目のセグメントを base64url → JSON として読み、`email` の文字列を返す。
- [ ] **Step 5: 成功を確認。** `cd RegistrationKit && swift test` → PASS。
- [ ] **Step 6: Commit** `git add RegistrationKit && git commit -m "Add RegistrationKit: email normalization and Apple email resolver"`

### Task 2: Supabase RPC クライアント

**Files:**
- Create: `RegistrationKit/Sources/RegistrationKit/Registration.swift`, `RegistrationKit/Sources/RegistrationKit/RegistrationAPI.swift`
- Test: `RegistrationKit/Tests/RegistrationKitTests/SupabaseRegistrationAPITests.swift`（`URLProtocol` スタブで通信を差し替える）

**Interfaces:**
- Produces:
  - `public struct Registration: Codable, Equatable, Sendable { public enum Source: String, Codable, Sendable { case apple, manual }; public let email: String; public let source: Source; public let appleUserID: String?; public let deleteToken: String; public let appVersion: String }`
  - `public protocol RegistrationAPI: Sendable { func register(_ registration: Registration) async throws; func unregister(email: String, deleteToken: String) async throws }`
  - `public struct SupabaseRegistrationAPI: RegistrationAPI { public init(baseURL: URL, anonKey: String, session: URLSession = .shared) }`
  - `public enum RegistrationAPIError: Error, Equatable { case httpStatus(Int) }`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func testRegisterPostsRPC() async throws {
  // stub は 204 を返す
  try await api.register(Registration(email: "a@b.jp", source: .apple, appleUserID: "001.abc", deleteToken: "T", appVersion: "1.6"))
  XCTAssertEqual(req.httpMethod, "POST")
  XCTAssertEqual(req.url?.absoluteString, "https://example.supabase.co/rest/v1/rpc/register_email")
  XCTAssertEqual(req.value(forHTTPHeaderField: "apikey"), "ANON")
  XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer ANON")
  XCTAssertEqual(req.value(forHTTPHeaderField: "Content-Type"), "application/json")
  XCTAssertEqual(jsonBody(req) as NSDictionary, ["p_email": "a@b.jp", "p_source": "apple", "p_apple_user_id": "001.abc", "p_delete_token": "T", "p_app_version": "1.6", "p_platform": "ios"])
}
func testRegisterManualSendsNullAppleUserID() async throws { /* p_apple_user_id が NSNull */ }
func testUnregisterPostsRPC() async throws { /* URL .../rpc/unregister_email, body ["p_email": "a@b.jp", "p_delete_token": "T"] */ }
func testNon2xxThrows() async { /* stub 500 → RegistrationAPIError.httpStatus(500) */ }
func testNetworkErrorPropagates() async { /* stub が URLError(.notConnectedToInternet) → URLError が投げられる */ }
```

- [ ] **Step 2: 失敗を確認。** `swift test --filter SupabaseRegistrationAPITests` → FAIL。
- [ ] **Step 3: 実装する。** `unregister` の戻り値（boolean）は読まない。行が無い場合も成功扱い（既に削除済み、または別の端末が合言葉を上書きした場合）。
- [ ] **Step 4: 成功を確認。** `swift test` → PASS。
- [ ] **Step 5: Commit** `git commit -m "Add Supabase registration RPC client"`

### Task 3: 端末の状態管理 RegistrationStore

**Files:**
- Create: `RegistrationKit/Sources/RegistrationKit/RegistrationStore.swift`
- Test: `RegistrationKit/Tests/RegistrationKitTests/RegistrationStoreTests.swift`（`FakeRegistrationAPI` と `UserDefaults(suiteName: UUID().uuidString)!` を使う）

**Interfaces:**
- Consumes: Task 1 `EmailAddress`, Task 2 `Registration`, `RegistrationAPI`
- Produces:

```swift
@MainActor public final class RegistrationStore: ObservableObject {
  public init(defaults: UserDefaults, api: RegistrationAPI, appVersion: String, makeToken: @escaping () -> String = { UUID().uuidString })
  @Published public private(set) var current: Registration?   // 登録済みなら非 nil
  @Published public private(set) var hasSkipped: Bool
  public var shouldShowPrompt: Bool { get }                    // current == nil && !hasSkipped
  public func register(email: String, source: Registration.Source, appleUserID: String?) async  // 端末保存→送信。失敗しても current は立つ
  public func skip()
  public func retryPendingUpload() async                        // 未送信があれば送る
  public func logout()                                          // current・未送信・スキップを消す
  public func deleteAccount() async throws                      // unregister 成功→logout。失敗→throw、状態は残す
}
```

UserDefaults のキー: `registration.current`（JSON）, `registration.pendingUpload`（Bool）, `registration.skipped`（Bool）。

- [ ] **Step 1: 失敗するテストを書く**

```swift
func testInitialStateShowsPrompt() { XCTAssertTrue(store.shouldShowPrompt) }
func testRegisterSavesNormalizedAndUploads() async { await store.register(email: " A@B.JP ", source: .manual, appleUserID: nil)
  XCTAssertEqual(store.current?.email, "a@b.jp"); XCTAssertEqual(api.registered.count, 1); XCTAssertFalse(store.shouldShowPrompt)
  XCTAssertEqual(defaults.bool(forKey: "registration.pendingUpload"), false) }
func testRegisterOfflineStillRegistersAndRetriesLater() async { api.failNext = URLError(.notConnectedToInternet)
  await store.register(email: "a@b.jp", source: .apple, appleUserID: "u"); XCTAssertNotNil(store.current); XCTAssertTrue(defaults.bool(forKey: "registration.pendingUpload"))
  let relaunched = RegistrationStore(defaults: defaults, api: api, appVersion: "1.6"); XCTAssertEqual(relaunched.current?.email, "a@b.jp")
  await relaunched.retryPendingUpload(); XCTAssertEqual(api.registered.count, 2); XCTAssertFalse(defaults.bool(forKey: "registration.pendingUpload")) }
func testRetryDoesNothingWhenNotPending() async { await store.retryPendingUpload(); XCTAssertEqual(api.registered.count, 0) }
func testSkipPersists() { store.skip(); XCTAssertFalse(RegistrationStore(defaults: defaults, api: api, appVersion: "1.6").shouldShowPrompt) }
func testLogoutClearsEverythingButKeepsServer() async { await store.register(...); store.logout()
  XCTAssertNil(store.current); XCTAssertTrue(store.shouldShowPrompt); XCTAssertEqual(api.unregistered.count, 0) }
func testLogoutThenRegisterUsesNewToken() async { /* makeToken が "T1","T2" を順に返す。2回目の register の deleteToken が "T2" */ }
func testDeleteAccountCallsUnregisterThenLogsOut() async throws { /* api.unregistered == [("a@b.jp","T1")], current == nil, shouldShowPrompt */ }
func testDeleteAccountFailureKeepsState() async { api.failNext = URLError(.notConnectedToInternet)
  do { try await store.deleteAccount(); XCTFail() } catch {}; XCTAssertNotNil(store.current) }
```

- [ ] **Step 2: 失敗を確認。** `swift test --filter RegistrationStoreTests` → FAIL。
- [ ] **Step 3: 実装する。**
- [ ] **Step 4: 成功を確認。** `swift test` → 全テスト PASS。
- [ ] **Step 5: Commit** `git commit -m "Add RegistrationStore with logout, delete and offline retry"`

### Task 4: Supabase の表と RPC

**Files:**
- Create: `supabase/translator_emails.sql`

- [ ] **Step 1: SQL を書く**

```sql
create table if not exists public.translator_emails (
  id bigint generated always as identity primary key,
  email text not null unique check (char_length(email) <= 254),
  source text not null check (source in ('apple', 'manual')),
  apple_user_id text,
  delete_token text not null check (char_length(delete_token) between 16 and 64),
  consented_at timestamptz not null default now(),
  platform text not null default 'ios',
  app_version text,
  created_at timestamptz not null default now()
);
alter table public.translator_emails enable row level security;
-- ポリシーは作らない（anon / authenticated は表を直接触れない）

create or replace function public.register_email(
  p_email text, p_source text, p_apple_user_id text, p_delete_token text, p_app_version text, p_platform text default 'ios'
) returns void language sql security definer set search_path = public as $$
  insert into translator_emails (email, source, apple_user_id, delete_token, app_version, platform)
  values (lower(trim(p_email)), p_source, p_apple_user_id, p_delete_token, p_app_version, p_platform)
  on conflict (email) do update set
    delete_token = excluded.delete_token,
    consented_at = now(),
    source = excluded.source,
    apple_user_id = coalesce(excluded.apple_user_id, translator_emails.apple_user_id),
    app_version = excluded.app_version;
$$;

create or replace function public.unregister_email(p_email text, p_delete_token text)
returns boolean language sql security definer set search_path = public as $$
  with d as (delete from translator_emails where email = lower(trim(p_email)) and delete_token = p_delete_token returning 1)
  select exists(select 1 from d);
$$;

revoke all on function public.register_email(text, text, text, text, text, text) from public;
revoke all on function public.unregister_email(text, text) from public;
grant execute on function public.register_email(text, text, text, text, text, text) to anon, authenticated;
grant execute on function public.unregister_email(text, text) to anon, authenticated;
```

- [ ] **Step 2: ユーザーに依頼。** Supabase ダッシュボード → SQL Editor で実行してもらう。実行されるまでは Task 5 以降を進めてよい。
- [ ] **Step 3: 実行後に curl で確認する**（anon キーは EigoTaisen から読む。テスト用アドレス `claude-test+<ランダム>@example.com`）
  - `register_email`（トークン A）→ 204
  - 大文字で同じアドレスを `register_email`（トークン B）→ 204（重複は上書き）
  - `unregister_email`（トークン A）→ `false`
  - `unregister_email`（トークン B）→ `true`（後片付けも兼ねる）
  - `GET /rest/v1/translator_emails` を anon で → `[]` または 401/permission エラー（直接は読めない）
- [ ] **Step 4: Commit** `git commit -m "Add Supabase schema for translator email registration"`

### Task 5: プロジェクトへの組み込み、パスワードゲートの削除、起動時の分岐

**Files:**
- Create: `EarTranslator/AppConfig.swift`, `EarTranslator/EarTranslator.entitlements`, `scripts/add_registration_to_xcodeproj.rb`
- Modify: `EarTranslator/EarTranslatorApp.swift`, `EarTranslator/ContentView.swift`（SettingsView の「ロック」と `isAuthenticated` を削除）, `EarTranslator.xcodeproj/project.pbxproj`（スクリプト経由）
- Delete: `EarTranslator/PasswordGateView.swift`

**Interfaces:**
- Consumes: Task 3 `RegistrationStore`, Task 2 `SupabaseRegistrationAPI`
- Produces:
  - `enum AppConfig { static let supabaseURL: URL; static let supabaseAnonKey: String; static var appVersion: String }`（`appVersion` は `CFBundleShortVersionString`）
  - `RegistrationStore` は `EarTranslatorApp` が `@StateObject` で持ち、`.environmentObject` で配下に渡す。
  - Task 6 の `RegistrationView()` と Task 7 の `AccountSection()` は、ここで差し込む場所だけ作る。中身は仮の `Text` でよい。

- [ ] **Step 0: 既存のビルドを直す（前提作業）。** 2026-12-15 時点で、`Pods/MLKitTranslate/Frameworks/MLKitTranslate.framework/MLKitTranslate`（バイナリ本体）が欠けている。そのため、未変更のコードでもデバイスビルドが `ld: framework 'MLKitTranslate' not found` で失敗する。
  - `pod install` で取り直す（直らなければ `pod deintegrate && pod install`）。
  - 未変更のコードでデバイスビルドが終了コード 0 になることを確認してから、次に進む。
- [ ] **Step 1: スクリプトを書く。** `scripts/add_registration_to_xcodeproj.rb`（xcodeproj gem）で次を行う。冪等にし、2回実行しても重複しないようにする。
  - ローカルパッケージ `RegistrationKit`（`XCLocalSwiftPackageReference`、relativePath `RegistrationKit`）を追加し、`EarTranslator` ターゲットに product `RegistrationKit` をリンクする。
  - 新しい Swift ファイルを `EarTranslator` グループに追加し、Sources ビルドフェーズに入れる。`Registration/` はサブグループにする。
  - `PasswordGateView.swift` の参照とビルドファイルを削除する。
  - 全ビルド構成に `CODE_SIGN_ENTITLEMENTS = EarTranslator/EarTranslator.entitlements` を設定する。
- [ ] **Step 2: entitlements を作る。** `com.apple.developer.applesignin = ["Default"]`。
- [ ] **Step 3: アプリ側を書き換える。**
  - `EarTranslatorApp`: `store.shouldShowPrompt` なら `RegistrationView`、そうでなければ `ContentView`。`.task { await store.retryPendingUpload() }` を付ける。
  - `SettingsView`: 「ロック」の Section を `AccountSection()` に置き換える。
- [ ] **Step 4: スクリプトを実行し、`pod install` 後もパッケージ参照が残ることを確認する。**
  `ruby scripts/add_registration_to_xcodeproj.rb && pod install && grep -c "XCLocalSwiftPackageReference" EarTranslator.xcodeproj/project.pbxproj` → 1 以上。
- [ ] **Step 5: デバイスビルド** → 終了コード 0。`grep -rn "isAuthenticated\|PasswordGate" EarTranslator` → 0 件。
- [ ] **Step 6: Commit** `git commit -m "Replace password gate with registration flow scaffolding"`

### Task 6: 登録画面

**Files:**
- Create: `EarTranslator/Registration/RegistrationView.swift`（Task 5 の仮の画面を置き換える）

**Interfaces:**
- Consumes: `@EnvironmentObject var store: RegistrationStore`, `AppleEmailResolver.resolve`, `EmailAddress.isValid`
- Produces: `struct RegistrationView: View { var onFinished: () -> Void = {} }`（設定画面からシートで出すときは閉じる処理を渡す）

- [ ] **Step 1: 実装する。** スペックの画面図どおり、Global Constraints の文言を使う。
  - `SignInWithAppleButton(.signUp)`:
    - `onRequest` で `requestedScopes = [.email]`。
    - 成功したら `AppleEmailResolver.resolve(email: credential.email, identityToken: credential.identityToken)` でアドレスを取り出す。
    - 取れたら `store.register(email:source:.apple, appleUserID: credential.user)`。
    - 取れなかったら、メール入力欄を開いて「メールアドレスを取得できませんでした。入力して登録してください」を表示する。
  - `ASAuthorizationError.canceled` は何も表示しない。それ以外のエラーは上と同じ案内を出す。
  - 「メールアドレスで登録 ›」をタップすると、入力欄と「同意して登録」ボタンが開く。
    - 入力欄: `.textContentType(.emailAddress)`, `.keyboardType(.emailAddress)`, `.textInputAutocapitalization(.never)`, `.autocorrectionDisabled()`。
    - ボタンは `EmailAddress.isValid` が false の間は無効にする。
  - 「スキップ」で `store.skip()`。
  - 登録またはスキップの後に `onFinished()` を呼ぶ。
- [ ] **Step 2: デバイスビルド** → 終了コード 0。
- [ ] **Step 3: Commit** `git commit -m "Add registration screen with Sign in with Apple and email input"`

### Task 7: 設定画面のアカウント欄（ログアウト・削除）

**Files:**
- Create: `EarTranslator/Registration/AccountSection.swift`（Task 5 の仮の画面を置き換える）

**Interfaces:**
- Consumes: `@EnvironmentObject var store: RegistrationStore`, Task 6 `RegistrationView(onFinished:)`
- Produces: `struct AccountSection: View`（`Form` の中に置く `Section`）

- [ ] **Step 1: 実装する。**
  - 未登録のとき: 「メールアドレスを登録」→ `RegistrationView` をシートで出す。
  - 登録済みのとき:
    - アドレスと「Appleで登録」/「メールで登録」を表示する。
    - 「ログアウト」→ 設定シートを閉じてから `store.logout()`（既存の「ロック」と同じく 0.3 秒遅らせる）。
    - 「アカウントを削除」（`role: .destructive`）→ 確認ダイアログ（確認文は Global Constraints のとおり）→ `try await store.deleteAccount()`。
      - 処理中はボタンを無効にして `ProgressView` を出す。
      - 失敗したら「削除できませんでした。通信状況を確認してもう一度お試しください」を表示する。
      - 成功したら設定シートを閉じる。
    - `source == .apple` のときは、フッターに「Apple との連携は iPhone の 設定 > [ユーザ名] > サインインとセキュリティ > Apple でサインイン から解除できます」と表示する。
- [ ] **Step 2: デバイスビルド** → 終了コード 0。
- [ ] **Step 3: Commit** `git commit -m "Add logout and account deletion to settings"`

### Task 8: プライバシー表記、バージョン、実機での通し確認

**Files:**
- Modify: `EarTranslator/PrivacyInfo.xcprivacy`, `docs/privacy.html`, `EarTranslator/Info.plist`

- [ ] **Step 1: `PrivacyInfo.xcprivacy` を更新する。** `NSPrivacyCollectedDataTypes` に1件追加する。
  - `NSPrivacyCollectedDataTypeEmailAddress`
  - Linked `true`、Tracking `false`
  - Purposes `NSPrivacyCollectedDataTypePurposeDeveloperAdvertising`
- [ ] **Step 2: `docs/privacy.html` を書き換える。**
  - 収集する情報: メールアドレス（任意）。
  - 取得方法: Apple でサインイン / 手入力。
  - 目的: お知らせメールの送付。
  - 保存先: Supabase。
  - 削除: アプリの「アカウントを削除」、またはメールでの問い合わせ。
  - 最終更新日: 2026年12月15日。
  - 音声・翻訳の記述はそのまま残す。
- [ ] **Step 3: バージョンを上げる。** `CFBundleShortVersionString` 1.6、`CFBundleVersion` 49。
- [ ] **Step 4: 実機にインストールする。**
  `xcodebuild ... -destination 'id=<実機UDID>' -allowProvisioningUpdates build` のあと、`xcrun devicectl device install app --device 8BC6D7A9-AAFE-5420-B28E-1649D2F34F26 <.app>` を実行する。
  - 署名や Capability（Sign in with Apple）でエラーが出たら、Xcode の Signing & Capabilities で追加するようユーザーに依頼する。
- [ ] **Step 5: ユーザーと一緒に実機で確認する**（ダッシュボードで行の増減も見る）。
  1. 初回起動で登録画面が出る。
  2. Apple で登録すると翻訳画面に進み、行が増える。
  3. 設定 → ログアウト → 登録画面に戻る。
  4. もう一度 Apple で登録 → 成功する（2回目の認可で JWT から取れることの確認）。
  5. 設定 → アカウントを削除 → 行が消える。
  6. メールアドレスで登録 → 自動入力の候補が出る → 登録できる。
  7. 機内モードで登録 → 翻訳画面に進む → 機内モードを解除して再起動 → 行が増える。
  8. 機内モードで削除 → エラーが出て、登録が残る。
  9. スキップ → 再起動しても登録画面が出ない。
- [ ] **Step 6: Commit** `git commit -m "Update privacy disclosures and bump to 1.6 (49)"`
