# minhtmltk — Tcl/Tk 用のミニマルな HTML ビューアウィジェット

minhtmltk は [Tkhtml 3](http://tkhtml.tcl.tk/) の上に作られた最小限の
webview ライブラリで、モダンな Tcl(snit メガウィジェット)から
Tkhtml3 を使う方法を示すサンプルコードとして書かれています。静的な
HTML/CSS の描画、リンク・フォーム・画像・テキスト選択の処理、簡単な
location/history 管理を備えています。ナビゲーションは、ローカルファイル
は最初から、http/https はオプトインで対応します。

意図的に小さく作られています: JavaScript なし、逐次読み込みなし、
キャッシュなし。本物のブラウザが必要なら
[hv3](http://tkhtml.tcl.tk/hv3.html) を、Tkhtml3 組み込みの読みやすい
サンプルコードが欲しいならこのプロジェクトをどうぞ。

## 必要なもの

- Tcl/Tk 8.6 以降(開発は 9.0 で行っています)
- Tkhtml 3
- tcllib (`snit`)
- tklib (`widget::scrolledwindow`、`<textarea>` で使用)
- tcltls — 任意。`https:` を使う場合のみ必要

## コマンド行からの使い方

`minhtmltk0.tcl` は *modulino* です: ライブラリとして `source` する
ことも、`wish` で直接実行することもできます。

```sh
# ローカルファイルを表示する
wish minhtmltk0.tcl --file=tests/html/001.html

# HTML 文字列をそのまま描画する
wish minhtmltk0.tcl --html='<h1>Hello, world!</h1>'

# web を閲覧する(http/https には --navigator=webnav が必要)
wish minhtmltk0.tcl --navigator=webnav --uri=https://example.com/
```

コマンド行オプションは POSIX long option 形式で統一しています:
`--name=value`、フラグの場合は `--name` だけ(`--name=1` の意味)。
各 `--name` はウィジェットオプション `-name` に対応します。

残りの引数はウィジェットのメソッド呼び出しとして実行され、結果が表示
されます。`Open` メソッド(コマンド行モード専用の便宜メソッド)は
指定 URI へ遷移します:

```sh
wish minhtmltk0.tcl --navigator=webnav Open http://localhost:8000/index.html
```

### キーバインド

| キー | 動作 |
|---|---|
| Up / Down / Left / Right | 1 行(単位)ずつスクロール |
| space / Next (PageDown) | 1 ページ下へスクロール |
| Prior (PageUp) | 1 ページ上へスクロール |
| Alt-Left / Alt-Right | 履歴を戻る / 進む |
| マウスホイール / Shift+ホイール | 縦 / 横スクロール |
| `<<Copy>>`(通常は Ctrl-C) | 選択テキストをコピー |

テキストはマウスで選択できます(クリック可能な要素の上を除く)。

## Tcl/Tk スクリプトからの使い方

`minhtmltk0.tcl` を `source` してウィジェットを作ります。ディレクトリを
`auto_path` に入れて `package require minhtmltk` でも読めます。
ライブラリの版は `::minhtmltk::version` にあります。

```tcl
package require Tk
source /path/to/minhtmltk/minhtmltk0.tcl
# または: lappend auto_path /path/to/minhtmltk; package require minhtmltk

pack [minhtmltk .browser -file index.html] -fill both -expand yes
```

相対パスの `-file`/`-uri` は `[pwd]` を基準に解決されます。

### コンテンツの読み込み

```tcl
.browser configure -html {<h1>Hello, world!</h1>}  ;# HTML 文字列
.browser nav loadURI other.html                    ;# ナビゲーション(取得+差し替え+履歴)
.browser load $uri $html                           ;# 低レベル: 差し替えのみ
```

### http/https の閲覧

デフォルトの navigator(`localnav`)はローカルファイル専用です。
`-navigator webnav` を渡すと http/https が有効になり、ページから参照
される stylesheet や画像も http 経由で取得されるようになります。

```tcl
pack [minhtmltk .browser -navigator webnav \
          -uri https://example.com/] -fill both -expand yes
```

`-navigator` には navigator の type 名(`localnav`, `webnav`)か、
自分で構築した navigator オブジェクト(例:
`[::minhtmltk::navigator::webnav %AUTO%]`)を渡せます。`https:` には
tcltls パッケージが必要で、初回使用時に読み込まれます。

### 主なオプション

| オプション | 意味 |
|---|---|
| `-file`, `-uri` | 読み込む URI(どちらも navigator の `-uri` の別名) |
| `-home` | 何も読み込まれていないときに読み込む URI |
| `-html` | 描画する HTML 文字列 |
| `-navigator` | navigator の type 名またはオブジェクト(生成時のみ) |
| `-scrollbar` | 作るスクロールバー: `both`(既定), `vertical`, `horizontal`, `none`(生成時のみ) |
| `-auto` | 文書が収まっている間は隠すスクロールバー: `both`(既定), `vertical`, `horizontal`, `none` |
| `-script-type` | どの `<script type=...>` を Tcl として実行するか(後述) |
| `-allow-script` | 文書中の Tcl 実行を許可するか。デフォルトは `-navigator` に依存(後述) |
| `-debug` | 真にすると logger の記録を stderr(`-debug-fh`)にも出力 |

### フォーム部品の多いページの表示が遅い(X11 のインプットメソッド)

X11 でインプットメソッド(ibus, fcitx)が動いていると、9.0.5 より前の
Tk はウィンドウを 1 つ作るたびにインプットメソッドと通信します。
そのため `<input>` が数百個あるページは、表示に 10 秒以上かかることが
あります。Tk 9.0.5 と 9.1.0 で修正されています。それより古い Tk では、
アプリケーションが次のポリシーを有効にできます:

```tcl
minhtmltk::lazyim install
```

これでインプットメソッドはディスプレイ全体で無効になり、テキスト入力
ウィジェット(`Entry`, `TEntry`, `Text` など)がキーボードフォーカスを
持つ間だけ有効になります。パスワード入力(`-show` が空でない)や、
disabled / readonly のウィジェットはテキスト入力ウィジェットとして
扱いません。アプリケーション全体の設定なので、
ウィジェットが自分から行うことはありません(`wish minhtmltk0.tcl` は
行います)。不要な環境(他のプラットフォーム、修正済みの Tk、
インプットメソッドが既に無効)では何もしません。
`minhtmltk::lazyim uninstall` で元の設定に戻ります。

```tcl
minhtmltk::lazyim exclude .port .count   ;# これらにはインプットメソッドを使わない
minhtmltk::lazyim include .port          ;# 取り消し
minhtmltk::lazyim filter {apply {w {     ;# または独自のルール
    expr {[minhtmltk::lazyim wants $w] && ![string match .log.* $w]}
}}}
```

`exclude` は、文字は打ち込むがインプットメソッドは不要なウィジェット
(数値だけを持つ spinbox など)を個別に除外します。`filter` には
コマンドプレフィックスを設定します。フォーカスを持つウィンドウを引数に
呼ばれ、真偽値を返します。これは組み込みのルールを置き換えます
(組み込みのルールは `minhtmltk::lazyim wants $w` で呼べます)。
ルールが評価されるのはフォーカスが移動した時です。フォーカスを持つ
ウィジェットの状態を変えた後は `minhtmltk::lazyim sync $w` を呼んで
下さい。詳細と計測結果:
[doc/tk-xim-slowness.md](doc/tk-xim-slowness.md)。

### ドキュメントの読み取り

`search` は CSS セレクタに対応する Tkhtml のノードハンドルを返します。
その先は通常の Tkhtml ノード API です。未知のウィジェットサブコマンド
は下層の Tkhtml ウィジェットに転送されます。

```tcl
set node [.browser search h2]           ;# CSS セレクタ -> ノード
[$node children] text                   ;# テキスト内容
$node property background-color         ;# 計算済みスタイル
.browser location get                   ;# 現在の URI
.browser nav history list               ;# 訪問した URI の一覧
.browser nav history go-offset -1       ;# 戻る
.browser state parameter get q          ;# 現在 URI のクエリパラメータ
.browser See $node_or_selector          ;# 見える位置へスクロール。見つからなければ 0
set img [.browser image capture]        ;# 描画結果を photo image として取得
```

`image capture` は Tkhtml 本来の `image` サブコマンドです(`$w image`
自体は minhtmltk の画像ローダーが使っています)。使い終わったら
`image delete` してください。`-scrollbar none` のときは
`-xscrollcommand`/`-yscrollcommand` と `xview`/`yview` で自前の
スクロールバーを繋げます。

ウィジェットは文書を読み込んだだけではキーボードフォーカスを取らず、
クリックされたときに取ります。最初から持たせたい場合は自分で `focus`
を呼んでください。

### イベント

ハンドラは全体にもノード単位にも登録できます。ハンドラ本体は `apply`
経由で実行され、`self`, `win`, `node`(別名 `this`)、`event`、`args`
が使えます。

```tcl
.browser on ready  { puts "document ready" }
.browser on click  { puts "clicked $node" }
.browser node event on $node click { puts "clicked exactly $node" }
```

イベント名は `ready`, `click`, `mousedown`, `mouseup`, `mouseover`,
`mouseout`, `mousemove`, `change`, `submit` などが使えます。

発火のルールはブラウザに倣っています。グローバルハンドラは他のハンドラの
有無に関係なくイベント 1 回につき 1 回だけ呼ばれ、`node` には最内の
ターゲットが入ります。タグ名や `tag.class` で登録したハンドラ
(`node event on h2 click ...`)はバブリングし、一致する祖先ごとに
1 回ずつ呼ばれます。特定ノードに登録したハンドラは、そのノードの
タグ/クラス別ハンドラを隠します(組込みの `<a>` ナビゲーションを
リンク単位で差し替える手段でもあります)。ハンドラ内で
`return -code break` すると、同じイベントの残りのハンドラは呼ばれません。

ハンドラは文書をロードするたび(`load`, `nav loadURI`, `-html`)に消えます。
文書をまたいで残したいものは `-persistent` を付けて登録します。対象は
グローバル、タグ、`tag.class` のハンドラで、ノード handle には使えません
(ノードは文書と共に消えるため)。永続ハンドラは組込みのハンドラより
先に実行されるので、既定の動作を抑止することもできます:

```tcl
.browser on -persistent ready { puts "another document is ready" }
.browser node event on -persistent a click {
    if {[string match app:* [$node attr href]]} {
        handle-app-link [$node attr href]
        return -code break     ;# 組込みのナビゲーションを行わない
    }
}
```

### 文書中のスクリプトと `-allow-script`

ドキュメントは Tcl コードを含むことができます:
`<script type="tcl">...</script>` は `$self`/`$win` をウィジェットに
束縛した状態で実行され、`on<event>` 属性(`onclick`, `onchange`, ...)
はイベントハンドラとして登録されます。これらはインタプリタへのフル
アクセス権で動くため、`-allow-script` オプションで制御されます:

- 指定しなかった場合、デフォルトの navigator(ローカルファイル専用)
  を使うウィジェットでは従来通り `yes`、`-navigator` を明示的に渡した
  場合は `no` になります — `webnav` で取得したリモート文書は信用でき
  ないためです。
- 明示的な `-allow-script yes`/`no` は常に優先されます。たとえば信頼
  できるスクリプト入りアプリを http で閲覧するには:

```sh
wish minhtmltk0.tcl --navigator=webnav --allow-script \
    --uri=http://localhost:8000/trusted-app.html
```

無視されたスクリプトは logger に記録されます(`--debug=1` で stderr
に表示されます)。

`<script type="tcl">` のハンドラ本体は `include/script-tag.tcl` に
あります。コマンド行から起動した場合は自動で読み込まれます。ライブラリ
として使う場合に必要なら、include ファイルを自分で source してください:

```tcl
foreach inc [glob /path/to/minhtmltk/include/*.tcl] { source $inc }
```

どの `type=` 値を Tcl と見なすかは `-script-type` で、スクリプトに
公開するオブジェクトの差し替えは `-script-self` で指定します。

## Navigator API — read / load 規約

scheme 機構は「取得」と「差し替え」を分離しています:

- **`read`** = 取得のみ。browser への副作用なし。各 scheme handler は
  `scheme <name> read $uriObj ?args?` を実装し、`uri`(redirect 追跡
  後の実効 URI)、`content-type`(不明なら `""`)、`body` をキーに持つ
  response dict を返します(http は `status` も追加)。
- **`load`** = ウィジェット側のコンテンツ差し替え
  (`.browser load $uri $html`)。location/history の更新も行います。
- **`nav loadURI`** = 両者を合成したナビゲーションの入口。

`read` は直接使うこともできます。navigator が対応している scheme を
問わずバイト列を取得する例:

```tcl
set res [.browser nav read logo.png -mode binary]
dict get $res content-type   ;# => image/png
```

新しい scheme に対応するには、`scheme <name> read` を定義する
`snit::macro` を書き(`navigator/scheme/http.tcl` 参照)、それを
navigator type に合成します(`navigator/webnav.tcl` 参照)。
`navigator/samplenav.tcl` は `localnav` の注釈付きコピーです。

アプリケーション自身が提供する scheme なら `-scheme-command` オプションの
方が簡単です。navigator にハンドラが無い scheme は
`{*}$cmd $scheme $uriObj ?-mode binary?` の形でこのコマンド接頭辞に
渡され、同じ response dict を返せばリンク・画像・スタイルシートの
全てがそこを通ります。

```tcl
proc app-read {scheme uriObj args} {
    dict create uri [$uriObj get] content-type text/html \
        body "<h1>[$uriObj path]</h1>"
}
pack [minhtmltk .browser -scheme-command app-read -uri app:/start]
```

## Python (tkinter) から使う

`python/` に tkinter 用のバインディングがあります。`HtmlView` がウィジェットを
包み、フォーム入力・ボタン・リンクを Python の関数で処理したり
(`view.on('submit', func)`)、`app:` スキームでページ自体を Python から
返したりできます。[python/README.md](python/README.md) を参照してください。

```python
from minhtmltk import HtmlView
view = HtmlView(root, html='<form><input name=q><input type=submit></form>')
view.on('submit', lambda ev: print(ev.form.get_all()))
```

## 開発者(とコーディングエージェント)向け

- [CLAUDE.md](CLAUDE.md) — 全体像: ファイル構成、実行方法、作法。
- [doc/architecture.md](doc/architecture.md) — ウィジェットの組み立て方、
  文書のライフサイクル、フォーム、イベント配送、navigator。
- [doc/tkhtml3-usage.md](doc/tkhtml3-usage.md) — 本プロジェクトが依存する
  Tkhtml 3 のコマンドと落とし穴、エンジン側ドキュメントへのリンク。

## テストの実行

```sh
cd tests
tclsh all.tcl                 # X ディスプレイが必要
# ヘッドレスなら:
xvfb-run -a tclsh all.tcl

# Python バインディング
cd ../python/tests && xvfb-run -a python3 -m unittest
```

## ライセンス

BSD スタイル。[LICENSE](LICENSE) を参照してください。
