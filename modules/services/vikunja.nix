# Native vikunja on the shared native postgres (modules/services/postgres)
# over its unix socket — peer auth, so no database password is involved.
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
    settings.service = {
      # Loopback-only: tailscale0 is a trusted interface (modules/core), so
      # keep vikunja behind caddy like the other public web apps.
      interface = lib.mkForce "127.0.0.1:3456";
      # Public-facing via caddy — disable open signups (temporarily flip to
      # true only if creating an initial local account without a DB restore).
      enableregistration = false;
    };
    environmentFiles = [ config.sops.templates."vikunja-env".path ];
  };

  # Module already sets after = [ "postgresql.target" ]; add wants so
  # starting vikunja pulls postgres up if it isn't running yet.
  systemd.services.vikunja.wants = [ "postgresql.target" ];

  sops.secrets."vikunja/service_secret" = { };
  sops.templates."vikunja-env".content = ''
    VIKUNJA_SERVICE_SECRET=${config.sops.placeholder."vikunja/service_secret"}
  '';
}
