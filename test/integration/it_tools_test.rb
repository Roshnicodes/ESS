require "test_helper"

class ItToolsTest < ActionDispatch::IntegrationTest
  setup do
    @emp = user("1025")
    @keys = %w[KRA_SSO_SECRET GEOHUB_SSO_SECRET GEOHUB_URL KRA_PORTAL_URL OLD_ESS_SSO_SECRET OLD_ESS_URL ASA_KRA_SSO_SECRET ASA_KRA_URL EXAM_URL EXAM_ACCESS_CODES APURTI_URL APURTI_SSO_SECRET LEAP_URL LEAP_SSO_SECRET]
    @env = ENV.to_h.slice(*@keys)
  end
  teardown { @keys.each { |k| ENV[k] = @env[k] } }

  test "menu shows the IT Tools for every employee" do
    sign_in @emp
    get authenticated_root_path
    %w[guest_house help_desk training geohub old_ess].each { |t| assert_match it_tool_path(t), response.body }
  end

  test "ASA KRA opens already signed in – link signed the way ASA KRA checks it" do
    ENV["ASA_KRA_SSO_SECRET"] = "asakra-secret"; ENV["ASA_KRA_URL"] = "https://asakra.asaindia.org"
    sign_in @emp
    get authenticated_root_path
    assert_match it_tool_path("asa_kra"), response.body
    get it_tool_path("asa_kra")
    uri = URI.parse(response.location)
    q = URI.decode_www_form(uri.query).to_h
    assert_equal "asakra.asaindia.org", uri.host
    assert_equal "/users/ess_sign_in/#{@emp.emp_code}", uri.path
    expected = OpenSSL::HMAC.hexdigest("SHA256", "asakra-secret", "#{@emp.emp_code}:#{q['expires_at']}")
    assert_equal expected, q["signature"]
  end

  test "Apurti and LEAP: not connected until set up, then a signed link with the employee code (their own password not needed)" do
    %w[APURTI_URL APURTI_SSO_SECRET LEAP_URL LEAP_SSO_SECRET].each { ENV[_1] = nil }
    sign_in @emp
    get it_tool_path("apurti")
    assert_redirected_to authenticated_root_path
    assert_match "not connected", flash[:alert]

    ENV["APURTI_URL"] = "https://apurti.example.org/"; ENV["APURTI_SSO_SECRET"] = "apurti-secret"
    ENV["LEAP_URL"] = "https://leap.example.org"; ENV["LEAP_SSO_SECRET"] = "leap-secret"
    get authenticated_root_path
    { "apurti" => [ "apurti.example.org", "apurti-secret" ], "leap" => [ "leap.example.org", "leap-secret" ] }.each do |tool, (host, secret)|
      assert_match it_tool_path(tool), response.body
      get it_tool_path(tool)
      uri = URI.parse(response.location)
      q = URI.decode_www_form(uri.query).to_h
      assert_equal [ host, "/ess/sign_in/#{@emp.emp_code}" ], [ uri.host, uri.path ]
      assert_equal OpenSSL::HMAC.hexdigest("SHA256", secret, "#{@emp.emp_code}:#{q['expires_at']}"), q["signature"]
      get authenticated_root_path
    end
  end

  test "Exam is only in the menu of PD HR / admin and the listed employees" do
    ENV["EXAM_URL"] = "https://exam.asaindia.org"; ENV["EXAM_ACCESS_CODES"] = nil
    sign_in @emp
    get authenticated_root_path
    assert_no_match it_tool_path("exam"), response.body
    get it_tool_path("exam")
    assert_redirected_to authenticated_root_path
    assert_match "do not have access", flash[:alert]

    laxmi = User.create!(emp_code: "1508", name: "Laxmi Bhadoriya", designation: "Manager HR", password: "123456")
    sign_in laxmi
    get authenticated_root_path
    assert_match it_tool_path("exam"), response.body
    get it_tool_path("exam")
    assert_redirected_to "https://exam.asaindia.org"

    sign_in user("HR001")
    get it_tool_path("exam")
    assert_redirected_to "https://exam.asaindia.org"
  end

  test "not connected yet → friendly message, no redirect away" do
    ENV["KRA_SSO_SECRET"] = nil
    sign_in @emp
    get it_tool_path("help_desk")
    assert_redirected_to authenticated_root_path
    assert_match "not connected", flash[:alert]
  end

  test "Help Desk link is signed exactly the way Key Result checks it" do
    ENV["KRA_SSO_SECRET"] = "kra-secret"; ENV["KRA_PORTAL_URL"] = "https://kra.asaindia.org"
    sign_in @emp
    get it_tool_path("help_desk")
    uri = URI.parse(response.location)
    q = URI.decode_www_form(uri.query).to_h
    assert_equal "kra.asaindia.org", uri.host
    assert_equal "/users/sign_in/#{@emp.emp_code}", uri.path
    assert_equal "help_desk", q["to"]
    # key-result Users::SessionsController#external_sign_in_payload: "code:to:expires_at"
    expected = OpenSSL::HMAC.hexdigest("SHA256", "kra-secret", "#{@emp.emp_code}:help_desk:#{q['expires_at']}")
    assert_equal expected, q["signature"]
    assert_in_delta 2.minutes.from_now.to_i, q["expires_at"].to_i, 5
  end

  test "GeoHub link is signed exactly the way GeoHub checks it" do
    ENV["GEOHUB_SSO_SECRET"] = "geo-secret"; ENV["GEOHUB_URL"] = "https://geohub.asaindia.org/"
    sign_in @emp
    get it_tool_path("geohub")
    uri = URI.parse(response.location)
    q = URI.decode_www_form(uri.query).to_h
    assert_equal "/ess/login/#{@emp.emp_code}", uri.path
    # document_portal SessionsController#valid_ess_signature?: "code:expires_at"
    assert_equal OpenSSL::HMAC.hexdigest("sha256", "geo-secret", "#{@emp.emp_code}:#{q['expires_at']}"), q["signature"]
  end

  test "unknown tool is not routed" do
    sign_in @emp
    get "/it-tools/payroll"
    assert_response :not_found
  end

  test "admin saves secrets in IT Tools Settings (stored encrypted) and the link works" do
    ENV["KRA_SSO_SECRET"] = nil; ENV["GEOHUB_SSO_SECRET"] = nil; ENV["GEOHUB_URL"] = nil
    sign_in user("ADMIN")
    get masters_it_tool_settings_path
    assert_response :success
    patch masters_it_tool_settings_path, params: { settings: { KRA_PORTAL_URL: "https://kra.asaindia.org", KRA_SSO_SECRET: "from-admin", GEOHUB_URL: "https://geohub.asaindia.org", GEOHUB_SSO_SECRET: "" } }
    raw = AppSetting.find_by!(key: "KRA_SSO_SECRET").value
    refute_includes raw, "from-admin"
    assert_equal "from-admin", AppSetting.get("KRA_SSO_SECRET")
    get it_tool_path("training")
    q = URI.decode_www_form(URI.parse(response.location).query).to_h
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", "from-admin", "ADMIN:training:#{q['expires_at']}"), q["signature"]
    # blank secret field keeps the saved value
    patch masters_it_tool_settings_path, params: { settings: { KRA_SSO_SECRET: "" } }
    assert_equal "from-admin", AppSetting.get("KRA_SSO_SECRET")
    get it_tool_path("geohub")
    assert_redirected_to authenticated_root_path      # GeoHub secret not set yet
  end

  test "only admin opens IT Tools Settings" do
    sign_in @emp
    get masters_it_tool_settings_path
    assert_redirected_to root_path
  end

  test "Old ESS: login page until its secret is set, then a signed link ess_sso.php checks" do
    ENV["OLD_ESS_SSO_SECRET"] = nil
    sign_in @emp
    get it_tool_path("old_ess")
    assert_redirected_to "https://ess.asaindia.org/"
    ENV["OLD_ESS_SSO_SECRET"] = "old-secret"
    get it_tool_path("old_ess")
    uri = URI.parse(response.location)
    q = URI.decode_www_form(uri.query).to_h
    assert_equal [ "ess.asaindia.org", "/ess_sso.php" ], [ uri.host, uri.path ]
    assert_equal @emp.emp_code, q["emp_code"]
    # old_ess_sso/ess_sso.php: hash_hmac('sha256', "$emp_code:$expires_at", secret)
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", "old-secret", "#{@emp.emp_code}:#{q['expires_at']}"), q["signature"]
  end
end
