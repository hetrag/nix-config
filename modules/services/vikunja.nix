# Native vikunja on the shared native postgres (modules/services/postgres)
# over its unix socket — peer auth, so no database password is involved.
#
# OIDC via authentik. The application/provider pair on the authentik side is
# created by hand (admin UI): slug "vikunja", confidential OAuth2 client with
# client ID "vikunja", strict redirect URI
# https://vikunja.jgelectronics.dk/auth/openid/authentik. Its client secret
# lives in sops (vikunja/oauth_client_secret) and is injected via vikunja-env.
{ config, lib, ... }:

{
  services.vikunja = {
    enable = true;
    frontendScheme = "https";
    frontendHostname = "vikunja.jgelectronics.dk";
    port = 3456;
    database = {
      type = "postgres";
      host = "/run/postgresql";
      user = "vikunja";
      database = "vikunja";
    };
    settings = {
      service = {
        # Loopback-only: tailscale0 is a trusted interface (modules/core), so
        # keep vikunja behind caddy like the other public web apps.
        interface = lib.mkForce "127.0.0.1:3456";
        # Public-facing via caddy — disable open local signups (OIDC users
        # are still provisioned on first login, gated by authentik policies).
        enableregistration = false;
      };
      auth = {
        # Keep local login enabled until OIDC is verified (and if CalDAV is
        # used with local credentials); can be flipped to false afterward.
        local.enabled = true;
        openid = {
          enabled = true;
          providers.authentik = {
            name = "Authentik";
            authurl = "https://auth.jgelectronics.dk/application/o/vikunja/";
            logouturl = "https://auth.jgelectronics.dk/application/o/vikunja/end-session/";
            clientid = "vikunja";
            scope = "openid profile email";
          };
        };
      };
    };
    environmentFiles = [ config.sops.templates."vikunja-env".path ];
  };

  # Module already sets after = [ "postgresql.target" ]; add wants so
  # starting vikunja pulls postgres up if it isn't running yet.
  systemd.services.vikunja.wants = [ "postgresql.target" ];

  sops.secrets."vikunja/service_secret" = { };
  sops.secrets."vikunja/oauth_client_secret" = { };
  sops.templates."vikunja-env".content = ''
    VIKUNJA_SERVICE_SECRET=${config.sops.placeholder."vikunja/service_secret"}
    VIKUNJA_AUTH_OPENID_PROVIDERS_AUTHENTIK_CLIENTSECRET=${config.sops.placeholder."vikunja/oauth_client_secret"}
  '';
}
