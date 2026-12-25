class Samcam < Formula
  desc "macOS menu-bar app for Samsung Smart TV webcams (VG-STC2000/3000/4000/5000)"
  homepage "https://github.com/yeswaraditya/samcam"
  url "https://github.com/yeswaraditya/samcam/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "335c3720334e71c7a5d19f5fd0c937123e417d66b017430586304e7c81e5d970"
  license "GPL-3.0-only"

  depends_on "libusb"
  depends_on :macos

  def install
    system "bash", "scripts/build.sh"
    prefix.install "dist/SamCam.app"
  end

  def caveats
    <<~EOS
      To launch SamCam:
        open #{opt_prefix}/SamCam.app
    EOS
  end
end
