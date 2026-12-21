require "capybara/rspec"
require "json"
require "open3"

# selenium-webdriver ships one selenium-manager per platform, and since 4.50
# two for Linux (linux-arm64 and linux-x86_64), so a bare glob can pick the
# wrong architecture. Match the binary to the current platform.
def selenium_manager_path
  bin_dir = File.join(Gem.loaded_specs["selenium-webdriver"].full_gem_path, "bin")
  arm = RbConfig::CONFIG["host_cpu"].match?(/arm|aarch64/)

  candidates =
    case RbConfig::CONFIG["host_os"]
    when /linux/ then [ arm ? "linux-arm64" : "linux-x86_64", "linux" ]
    when /darwin/ then [ "macos" ]
    else [ "windows" ]
    end

  candidates
    .map { |dir| Dir.glob(File.join(bin_dir, dir, "selenium-manager*")).first }
    .compact
    .first || raise("No selenium-manager binary found for #{RbConfig::CONFIG['host_os']}/#{RbConfig::CONFIG['host_cpu']}")
end

# Selenium Manager's default resolution prefers a chromedriver already on
# PATH over downloading one that matches the installed Chrome version. Dev
# machines can have a stale one there (e.g. from an old nvm-installed npm
# package), so ask Selenium Manager to ignore PATH and fetch/cache a driver
# that actually matches the local Chrome build.
def system_matched_chromedriver_path
  @system_matched_chromedriver_path ||= begin
    selenium_manager = selenium_manager_path
    Selenium::WebDriver::Platform.assert_executable(selenium_manager)

    stdout, stderr, status = Open3.capture3(
      selenium_manager, "--browser", "chrome", "--skip-driver-in-path", "--output", "json"
    )
    raise "Selenium Manager failed to resolve a chromedriver: #{stderr}" unless status.success?

    driver_path = JSON.parse(stdout).dig("result", "driver_path")
    raise "Selenium Manager did not return a chromedriver path: #{stdout}" if driver_path.blank?

    driver_path
  end
end

# Capybara 3.40.0 (still the latest release) ends ChromeDriver#reset! with
# CDP Storage.clearDataForOrigin(origin: "*"). Chrome 159 validates the
# origin and rejects the wildcard ("* is not a valid URL"), so every system
# spec errors in its teardown. Swap that one call for equivalents Chrome
# still accepts: clear every cookie in the browser, then clear the remaining
# storage types for the app server's origin, the only origin specs store
# anything in. Remove this once Capybara ships a fix.
module CapybaraChromeWildcardClearFix
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")

    other_types = params[:storageTypes].to_s.split(",") - [ "cookies" ]
    base_url = Capybara.current_session.server&.base_url
    return if other_types.empty? || base_url.nil?

    super(cmd, origin: base_url, storageTypes: other_types.join(","))
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChromeWildcardClearFix)

Capybara.register_driver :selenium_chrome_headless do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.add_argument("--headless=new")
  options.add_argument("--disable-gpu")
  options.add_argument("--no-sandbox")
  options.add_argument("--window-size=1400,1400")

  service = Selenium::WebDriver::Service.chrome(path: system_matched_chromedriver_path)

  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options, service: service)
end

# Fixed rather than random, but only when the real-OIDC tier is actually
# running — its client redirect_uri is registered with the stub OIDC server
# ahead of time and needs a deterministic port. Every other system spec
# keeps Capybara's normal dynamic port selection, so a stray process already
# holding 31337 can't break the whole suite for specs that don't need this.
# ENV["REAL_OIDC"] == "1" alone isn't enough to detect that tier, the same
# way it isn't in spec/spec_helper.rb's coverage relaxation: it only lifts
# rails_helper.rb's default exclusion filter, so `REAL_OIDC=1 bundle exec
# rspec` with no --tag would run the full suite and pin every system spec
# to this port too. Require the documented --tag/-t real_oidc invocation.
# See spec/support/real_oidc_helpers.rb and docs/testing/real_oidc_stub.md.
real_oidc_tag_invocation = ARGV.each_cons(2).any? { |flag, value| %w[--tag -t].include?(flag) && value == "real_oidc" }
if ENV["REAL_OIDC"] == "1" && real_oidc_tag_invocation
  Capybara.server_host = "localhost"
  Capybara.server_port = 31337
end

RSpec.configure do |config|
  config.before(:each, type: :system) do
    WebMock.disable_net_connect!(allow_localhost: true)
    driven_by :selenium_chrome_headless
  end
end
