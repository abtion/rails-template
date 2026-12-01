# frozen_string_literal: true

require "capybara/rspec"

# Configure Selenium WebDriver Logger
Selenium::WebDriver.logger.ignore(:capabilities)

# Default driver registrations
# https://github.com/teamcapybara/capybara/blob/master/lib/capybara/registrations/drivers.rb

Capybara.configure do |config|
  config.server_port = 9887 + ENV["TEST_ENV_NUMBER"].to_i
  config.default_max_wait_time = 5
end

# Chrome 158+ rejects the "*" origin that Capybara 3.40.0 passes to
# Storage.clearDataForOrigin when it resets a session, so every system spec
# errors in its teardown:
#   https://github.com/teamcapybara/capybara/issues/2865
# Older Chrome keeps the "*" call: clearing per origin leaves sessionStorage
# behind there.
# Remove this once a Capybara release stops passing "*".
module ChromeResetWildcardOriginFallback
  private

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    return unless params[:storageTypes].include?("local_storage")

    visited_origins.each { |origin| super(cmd, { origin:, storageTypes: "local_storage" }) }
  end

  def visited_origins
    urls = execute_cdp("Page.getNavigationHistory")["entries"].pluck("url")
    urls.map { |url| Addressable::URI.parse(url).origin }.uniq.grep(/\Ahttp/)
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWildcardOriginFallback)

# Rails doesn't respect the driver settings provided directly to capybara:
# https://github.com/rails/rails/issues/34379
#
# So we set it the rails way instead of the capybara way
RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by(:selenium, using: ENV.fetch("CAPYBARA_DRIVER", "headless_chrome").to_sym,
                         screen_size: [1920, 1080]) do |capabilities|
      capabilities.add_argument("--no-sandbox") if ENV["CAPYBARA_NO_SANDBOX"].present?

      # Until this is released:
      #   https://github.com/SeleniumHQ/selenium/pull/13271
      # Use the recommended workaround:
      #   https://github.com/SeleniumHQ/selenium/pull/13271#issuecomment-1854042830
      capabilities.add_argument("--headless=new") if capabilities.args.delete("--headless")
    end
  end
end
