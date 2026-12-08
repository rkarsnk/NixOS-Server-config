# EPGStationで録画したTSのCMカット＋エンコードを行う専用作業コンテナ(cmcut)をデプロイする。
#
# EPGStationコンテナ(epgstation.nix)はupstreamの更新に追従してイメージごと入れ替わるため、
# そちらにCMカット用のツールやスクリプトを足し込むような改変はしない。代わりに独立した
# 作業用コンテナを用意し、録画ディレクトリ(/srvdata/epgstation/recorded)だけを共有する。
# 録画TSはEPGStationが管理する原本なので、このコンテナからは読み取り専用(:ro)でマウントし、
# recordedには絶対に書き込まない。作業ファイル・完成品は/srvdata/cmcut(コンテナ内/work)に置き、
# 完成したMP4は/work/out(ホスト側/srvdata/cmcut/out)に出力する。
#
# 処理方針(マスター方式):
#   - ffmpegでCM区間をカットし、映像はMPEG2のまま再エンコードせずMP4コンテナへ入れる
#     (これを保存用マスターとする)。
#   - 別途、Apple 1080p60相当のパラメータでエンコードした視聴用の出力も作る。
#   - アニメでは音声と映像の同期(リップシンク)の正確さが最優先。カット位置や
#     タイムスタンプの扱いで音ズレを起こさないことを画質・容量より優先する。
#
# イメージは公開イメージ jrottenberg/ffmpeg:7.1-alpine (ffmpeg/ffprobe入り) を
# mirakurunやmariadb-epgと同じくレジストリからpullして使う(ローカルビルドはしない)。
#
# 常駐デーモンではなく、ポートも公開しないバッチ用ワーカーなので、イメージ既定の
# entrypoint(ffmpeg)を/bin/shで上書きし、何もせずsleepで待機させておく。
# 普段は起動せず(autoStart=false)、必要なときだけ手動で起動して podman exec で使う:
#   sudo systemctl start podman-cmcut.service
#   sudo podman exec cmcut ffprobe /recorded/<録画ファイル>.m2ts
#   sudo podman exec cmcut ffmpeg -i /recorded/<録画ファイル>.m2ts ... /work/out/<出力>.mp4
#   sudo systemctl stop podman-cmcut.service   # 作業が終わったら停止する
# (待機中のコンテナ内プロセスはsleepだけなので、起動しっぱなしでも負荷はほぼない)
#
# rootful podmanで動かす(epgstationと同じ側)。commute2invoiceは常駐してポートを公開する
# Webアプリなので専用の非rootユーザー+rootless podmanで隔離しているが、cmcutは
# デーモンでもなくネットワークにサービスを公開しないため、攻撃面が小さく専用ユーザーを
# 作るメリットが薄い。また入力のrecordedはepgstationコンテナ(rootful)がroot所有で
# 書き込むファイルであり、rootfulにしておけば権限やsubuidマッピングを気にせず読める。
#
# エンコードは長時間CPUを占有するため、SSHや録画(mirakurun/epgstation)・PVE等の
# 他サービスを圧迫しないよう低優先度で動かす:
#   - podmanの--cpu-shares=256(既定1024に対する相対的な降格。CPUが空いていれば全力で使える)
#   - systemdユニット側でNice=10、CPUWeight/IOWeight=25(既定100)に下げる
# 絶対値の上限(--cpus / --memory)はホストのCPU数・メモリ量を確認してから別途決める
# (今回は入れていない)。

{ ... }:

{
  systemd.tmpfiles.rules = [
    "d /srvdata/cmcut 0755 root root -"
    "d /srvdata/cmcut/out 0755 root root -"
  ];

  # oci-containersが生成するpodman-cmcut.serviceを上書きし、低優先度で動かす。
  systemd.services."podman-cmcut" = {
    serviceConfig = {
      Nice = 10;
      CPUWeight = 25;
      IOWeight = 25;
    };
  };

  virtualisation.oci-containers.containers.cmcut = {
    image = "jrottenberg/ffmpeg:7.1-alpine";
    # 必要なときだけ `sudo systemctl start podman-cmcut.service` で起動する。
    autoStart = false;
    # イメージ既定のentrypoint(ffmpeg)を上書きし、podman exec用に待機させておく。
    entrypoint = "/bin/sh";
    cmd = [ "-c" "while :; do sleep 86400; done" ];
    volumes = [
      # 録画TSの入力(読み取り専用。recordedには絶対に書き込まない)
      "/srvdata/epgstation/recorded:/recorded:ro"
      # 作業・出力(完成MP4は/work/outに出す)
      "/srvdata/cmcut:/work"
    ];
    environment.TZ = "Asia/Tokyo";
    extraOptions = [ "--cpu-shares=256" ];
  };
}
