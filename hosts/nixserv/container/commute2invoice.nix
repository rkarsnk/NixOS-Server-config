# commute2invoice(交通費精算Webアプリ)をpodmanコンテナとしてデプロイする。
#
# アプリ本体(Dockerfile・Goソース)とNixOSモジュールは rkarsnk/commute2invoice で管理しており、
# ここではflake input commute2invoice の nixosModules.commute2invoice を読み込むだけ。
# 専用の非rootユーザー(commute2invoice)によるrootless podmanで、flakeのソースツリーから
# イメージをビルドして起動する。DBは/srvdata/commute2invoice(RAID1)に永続化し、ポート8080で公開する。
# 詳細は commute2invoice リポジトリの nixos-module.nix 冒頭コメントを参照。
#
# アプリを更新する場合は、このリポジトリで `nix flake update commute2invoice` して
# flake.lockを更新し、nixos-rebuild switch する(イメージの再ビルドとコンテナ再起動が自動で走る)。

{ inputs, ... }:

{
  imports = [ inputs.commute2invoice.nixosModules.commute2invoice ];

  # 既定値(port = 8080, dataDir = "/srvdata/commute2invoice", user = "commute2invoice")のまま使う。
}
