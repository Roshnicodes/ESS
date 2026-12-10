# Admin: addresses and single sign-on secrets for IT Tools (Key Result portal, GeoHub).
# A secret field left blank keeps the saved value; secrets are stored encrypted and never shown again.
class Masters::ItToolSettingsController < ApplicationController
  before_action { raise CanCan::AccessDenied, "Only admin can change IT Tools settings" unless current_user.admin? }

  FIELDS = {
    "KRA_PORTAL_URL"    => [ "Key Result portal address", "https://kra.asaindia.org" ],
    "KRA_SSO_SECRET"    => [ "Key Result secret (ESS_SSO_SECRET on the Key Result server)", nil ],
    "GEOHUB_URL"        => [ "GeoHub address", "https://geohub.asaindia.org" ],
    "GEOHUB_SSO_SECRET" => [ "GeoHub secret (ESS_LOGIN_SECRET on the GeoHub server)", nil ],
    "OLD_ESS_URL"        => [ "Old ESS address", "https://ess.asaindia.org" ],
    "OLD_ESS_SSO_SECRET" => [ "Old ESS secret (same value inside ess_sso.php on the old ESS) – blank = old ESS opens its login page", nil ],
    "ASA_KRA_URL"        => [ "ASA KRA address", "https://asakra.asaindia.org" ],
    "ASA_KRA_SSO_SECRET" => [ "ASA KRA secret (ESS_SSO_SECRET on the ASA KRA server)", nil ],
    "APURTI_URL"         => [ "Apurti (Asset Management) address – blank = Apurti shows “not connected yet”", nil ],
    "APURTI_SSO_SECRET"  => [ "Apurti secret (ESS_SSO_SECRET on the Apurti server)", nil ],
    "LEAP_URL"           => [ "LEAP address – blank = LEAP shows “not connected yet”", nil ],
    "LEAP_SSO_SECRET"    => [ "LEAP secret (ESS_SSO_SECRET on the LEAP server)", nil ],
    "EXAM_URL"           => [ "Exam portal address (opens its own login) – blank = Exam shows “not connected yet”", nil ],
    "EXAM_ACCESS_CODES"  => [ "Who else sees Exam (besides PD HR / admin) – employee codes, comma separated", ExternalAppLink::EXAM_DEFAULT_CODES ]
  }.freeze

  def show
    @suggested_secret = SecureRandom.hex(32)
  end

  def update
    changed = []
    FIELDS.each_key do |key|
      value = params.dig(:settings, key).to_s.strip
      next if key.in?(AppSetting::SECRET_KEYS) && value.blank? && !params.dig(:clear, key).present?
      next if !key.in?(AppSetting::SECRET_KEYS) && value == AppSetting.get(key).to_s
      AppSetting.set!(key, value, by: current_user)
      changed << key
    end
    current_user.log_activity!(:it_tool_settings_changed, details: { keys: changed }) if changed.any?
    redirect_to masters_it_tool_settings_path, notice: changed.any? ? "Saved: #{changed.join(', ')}." : "Nothing changed."
  end
end
