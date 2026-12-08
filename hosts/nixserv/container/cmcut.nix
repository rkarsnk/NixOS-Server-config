# EPGStationで録画したTSのCMカット＋エンコードを行う常駐WebUIコンテナ(cmcut)をデプロイする。
#
# EPGStationコンテナ(epgstation.nix)はupstreamの更新に追従してイメージごと入れ替わるため、
# そちらにCMカット用のツールやスクリプトを足し込むような改変はしない。代わりに独立した
# コンテナを用意し、録画ディレクトリ(/srvdata/epgstation/recorded)だけを共有する。
# 録画TSはEPGStationが管理する原本なので、このコンテナからは読み取り専用(:ro)でマウントし、
# recordedには絶対に書き込まない。作業ファイル・完成品は/srvdata/cmcut(コンテナ内/work)に置き、
# 完成ファイルは/work/out(ホスト側/srvdata/cmcut/out)に出力する。
#
# 使い方: LAN内のブラウザで http://192.168.24.50:8890/ を開き、
#   TSを選択 → 「CM区間を検出」 → 保持区間を確認・修正 → 「エンコード実行」 → ダウンロード
# 認証は入れていない。LAN内利用前提なので、ポート8890をLANの外へ公開しないこと。
#
# 処理方針(2026-12-06の試行で確定した「cut4」方式を固定パイプラインとして自動化したもの。
# 詳細は cmcut/app/cmcut_pipeline.sh の冒頭コメントを参照):
#   - CM区間はComskipで自動検出する。WebUIの区間入力欄は検出結果の確認・修正用。
#   - カット位置はキーフレームにスナップし、映像はMPEG2のまま再エンコードせずに連結する。
#   - 音声は映像と同一の時刻範囲をPCMで連結し、AAC 192kへ一度だけエンコードする。
#   - これを保存用マスター(.ts/.mp4)とし、映像と音声の同期・継ぎ目・デコードエラーを
#     自動検証する。必要ならマスターからApple 1080p60相当の視聴用エンコードも作る。
#   - アニメでは音声と映像の同期(リップシンク)の正確さが最優先。画質・容量より優先する。
#
# イメージは cmcut/Dockerfile (Debianベース。Comskipのソースビルド + ffmpeg + python3)を
# epgstationと同じく起動前のsystemd oneshotサービス(cmcut-build-image)でビルドする。
# ビルドはホスト起動時などサービスの開始時に走り、変更がなければキャッシュが効く。
# nixos-rebuild switchだけではDockerfileの変更を検知できないため、変更後は手動で再ビルドする
# (依存関係によりpodman-cmcutも再起動される。実行中のジョブは中断されるので注意):
#   sudo systemctl restart cmcut-build-image.service
# Debian・Comskipを最新に更新したい場合は、先にキャッシュなしでビルドしておく:
#   sudo podman build --pull=always --no-cache -t localhost/cmcut:latest /opt/etc/nixos-config/hosts/nixserv/container/cmcut
#   sudo systemctl restart podman-cmcut.service
# WebUI・パイプライン(cmcut/app/)とcomskip.iniはイメージに含めずマウントしているので、
# 変更の反映は sudo systemctl restart podman-cmcut.service だけでよい。
#
# rootful podmanで動かす(epgstationと同じ側)。入力のrecordedはepgstationコンテナ(rootful)が
# root所有で書き込むファイルであり、rootfulにしておけば権限やsubuidマッピングを気にせず読める。
# commute2invoiceのような専用ユーザー+rootlessの隔離はない分、ホスト側で書き込めるのは
# /srvdata/cmcutだけに絞り、特権やデバイスは渡さない。
#
# エンコードは長時間CPUを占有するため、SSHや録画(mirakurun/epgstation)・PVE等の
# 他サービスを圧迫しないよう低優先度で動かす:
#   - podmanの--cpu-shares=256(既定1024に対する相対的な降格。CPUが空いていれば全力で使える)
#   - systemdユニット側でNice=10、CPUWeight/IOWeight=25(既定100)に下げる
# 絶対値の上限(--cpus / --memory)はホストのCPU数・メモリ量を確認してから別途決める
# (今回は入れていない)。

{ config, ... }:

let
  confDir = "/opt/etc/nixos-config/hosts/nixserv/container/cmcut";
  imageName = "localhost/cmcut:latest";
in
{
  systemd.tmpfiles.rules = [
    "d /srvdata/cmcut 0755 root root -"
    "d /srvdata/cmcut/out 0755 root root -"
    "d /srvdata/cmcut/jobs 0755 root root -"
  ];

  systemd.services.cmcut-build-image = {
    description = "Comskip・ffmpeg入り cmcut podmanイメージをビルドする";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Delegate = true;
      ExecStart = "${config.virtualisation.podman.package}/bin/podman build -f ${confDir}/Dockerfile -t ${imageName} ${confDir}";
    };
  };

  # oci-containersが生成するpodman-cmcut.serviceより先にローカルイメージを作成する。
  # あわせてユニットの設定を上書きし、低優先度で動かす。
  systemd.services."podman-cmcut" = {
    after = [ "cmcut-build-image.service" ];
    requires = [ "cmcut-build-image.service" ];
    serviceConfig = {
      Nice = 10;
      CPUWeight = 25;
      IOWeight = 25;
    };
  };

  virtualisation.oci-containers.containers.cmcut = {
    image = imageName;
    pull = "never";
    autoStart = true;
    cmd = [ "python3" "/app/cmcut_web.py" ];
    ports = [ "8890:8890" ];
    volumes = [
      # 録画TSの入力(読み取り専用。recordedには絶対に書き込まない)
      "/srvdata/epgstation/recorded:/recorded:ro"
      # 作業・出力(完成ファイルは/work/outに出す)
      "/srvdata/cmcut:/work"
      # WebUIとパイプライン
      "${confDir}/app:/app:ro"
      # 読み取り専用の/appの中に重ねるため、マウント先としてapp/comskip.ini(中身は
      # プレースホルダ)をリポジトリに置いてある。設定の実体はこちら側。
      "${confDir}/comskip.ini:/app/comskip.ini:ro"
    ];
    environment.TZ = "Asia/Tokyo";
    extraOptions = [ "--cpu-shares=256" ];
  };
}
