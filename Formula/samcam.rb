class Samcam < Formula
  desc "macOS menu-bar app for Samsung Smart TV webcams (VG-STC2000/3000/4000/5000)"
  homepage "https://github.com/yeswaraditya/samcam"
  url "https://github.com/yeswaraditya/samcam/archive/refs/tags/v1.1.0.tar.gz"
  sha256 "263238f50cc479fff957de6b944f2a8ea54564f31cdf0ad7d8ccb12a32cde57a"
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
