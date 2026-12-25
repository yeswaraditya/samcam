class Samcam < Formula
  desc "macOS menu-bar app for Samsung Smart TV webcams (VG-STC2000/3000/4000/5000)"
  homepage "https://github.com/yeswaraditya/samcam"
  url "https://github.com/yeswaraditya/samcam/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "335c3720334e71c7a5d19f5fd0c937123e417d66b017430586304e7c81e5d970"
  license "GPL-3.0-only"
  head "https://github.com/yeswaraditya/samcam.git", branch: "main"

  depends_on "pkg-config" => :build
  depends_on "libusb"
  depends_on :macos

  # Firmware images are fetched from the upstream loader repository at install time.
  resource "raptor-firmware" do
    url "https://raw.githubusercontent.com/ondrej-zary/samsung-tvcam-fwloader/31588de7a27bfa670df82adeed568b47af6466ef/raptor_firmware.img"
    sha256 "87577a22b9438c7487b6813be4c13a2e7102423cd0ad095097947d788ee4bdae"
  end

  resource "falcon-firmware" do
    url "https://raw.githubusercontent.com/ondrej-zary/samsung-tvcam-fwloader/31588de7a27bfa670df82adeed568b47af6466ef/FalconFW.bin"
    sha256 "df71a001ec9045d9115b482f76cffe5e30dfac5fe26e7ef8a2bd25854af20b84"
  end

  resource "falconplus-firmware" do
    url "https://raw.githubusercontent.com/ondrej-zary/samsung-tvcam-fwloader/31588de7a27bfa670df82adeed568b47af6466ef/FalconPlus_FW.bin"
    sha256 "99292466b297d6c0da80e873b7df3a622885647af42e9a8ae2a62a897ff59722"
  end

  resource "heron-firmware" do
    url "https://raw.githubusercontent.com/ondrej-zary/samsung-tvcam-fwloader/31588de7a27bfa670df82adeed568b47af6466ef/Heron_Ext_FW.bin"
    sha256 "6d4419d7d055ae8db5e669d1a12c52cd762ba76c3069a753a1c08070f8a76c3c"
  end

  def install
    system "bash", "scripts/build.sh"
    prefix.install "dist/SamCam.app"
    bin.install "dist/samsung_tvcam_fwload"

    firmware_dir = share/"samcam/firmware"
    firmware_dir.mkpath
    {
      "raptor-firmware" => "raptor_firmware.img",
      "falcon-firmware" => "FalconFW.bin",
      "falconplus-firmware" => "FalconPlus_FW.bin",
      "heron-firmware" => "Heron_Ext_FW.bin",
    }.each do |resource_name, filename|
      resource(resource_name).stage do
        source = Dir["*"].find { |path| File.file?(path) }
        odie "Firmware resource #{resource_name} did not contain a file" unless source
        firmware_dir.install source => filename
      end
    end

    # Also place firmware inside the app bundle so a copied .app can still load.
    app_fw = prefix/"SamCam.app/Contents/Resources/firmware"
    app_fw.mkpath
    firmware_dir.children.each { |file| app_fw.install_symlink file }
  end

  def caveats
    <<~EOS
      SamCam looks for samsung_tvcam_fwload on PATH, in the Homebrew prefix,
      or via the SAMCAM_FWLOADER environment variable.

      Firmware images are installed to:
        #{opt_share}/samcam/firmware

      To launch SamCam:
        open #{opt_prefix}/SamCam.app
    EOS
  end
end
