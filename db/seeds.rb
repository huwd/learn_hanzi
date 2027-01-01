# Seeds for local development only. Reference data (dictionary, HSK tags,
# stroke order and so on) comes from provisioning, not from here: see
# bin/bootstrap and docs/local-development.md.

if Rails.env.development?
  # The canned user of the Imposter OIDC stub (bin/oidc_stub), made an admin
  # so the admin pages work locally. Sign-in finds users by provider and uid,
  # so the first stub sign-in reuses this record.
  # Keep in step with spec/support/imposter/config/imposter-config.yaml.
  stub_user = User.find_or_initialize_by(provider: "oidc", uid: "test-user")
  stub_user.email_address = "oidc-stub@learn-hanzi.test"
  stub_user.admin = true
  stub_user.save!

  puts "Seeded #{stub_user.email_address} (admin) for the local OIDC stub"
end
