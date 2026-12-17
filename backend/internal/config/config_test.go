package config

import (
	"testing"
	"time"
)

func clearConfigEnv(t *testing.T) {
	t.Helper()

	keys := []string{
		"APP_ENV",
		"HTTP_ADDR",
		"SCYLLA_HOSTS",
		"SCYLLA_PORT",
		"SCYLLA_KEYSPACE",
		"SCYLLA_USERNAME",
		"SCYLLA_PASSWORD",
		"SCYLLA_USER",
		"SCYLLA_PASS",
		"SCYLLA_DC",
		"SCYLLA_TLS",
		"SCYLLA_CA_FILE",
		"SCYLLA_CONNECT_RETRIES",
		"SCYLLA_CONNECT_RETRY_DELAY",
		"SCYLLA_CONNECT_TIMEOUT",
		"SCYLLA_NUM_CONNS",
		"JWT_ACCESS_SECRET",
		"JWT_REFRESH_SECRET",
		"ACCESS_TOKEN_TTL_MINUTES",
		"REFRESH_TOKEN_TTL_HOURS",
		"AUTH_MAX_FAILED_LOGINS",
		"AUTH_LOCK_DURATION",
		"AUTH_ACTIVATION_CODE_TTL",
	}

	for _, key := range keys {
		t.Setenv(key, "")
	}
}

func TestLoadDefaults(t *testing.T) {
	clearConfigEnv(t)

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() returned error: %v", err)
	}

	if cfg.HTTPAddr != ":8080" {
		t.Errorf("HTTPAddr = %q, want :8080", cfg.HTTPAddr)
	}
	if cfg.ScyllaPort != 9042 {
		t.Errorf("ScyllaPort = %d, want 9042", cfg.ScyllaPort)
	}
	if cfg.AccessTokenTTL != 15*time.Minute {
		t.Errorf("AccessTokenTTL = %v, want 15m", cfg.AccessTokenTTL)
	}
	if cfg.RefreshTokenTTL != 168*time.Hour {
		t.Errorf("RefreshTokenTTL = %v, want 168h", cfg.RefreshTokenTTL)
	}
	if cfg.MaxFailedLogins != 5 {
		t.Errorf("MaxFailedLogins = %d, want 5", cfg.MaxFailedLogins)
	}
	if cfg.LockDuration != 15*time.Minute {
		t.Errorf("LockDuration = %v, want 15m", cfg.LockDuration)
	}
	if cfg.ActivationCodeTTL != 15*time.Minute {
		t.Errorf("ActivationCodeTTL = %v, want 15m", cfg.ActivationCodeTTL)
	}
}

func TestLoadAuthenticationSecrets(t *testing.T) {
	clearConfigEnv(t)

	access := "0123456789abcdef0123456789abcdef"
	refresh := "abcdef0123456789abcdef0123456789"

	t.Setenv("JWT_ACCESS_SECRET", access)
	t.Setenv("JWT_REFRESH_SECRET", refresh)

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() returned error: %v", err)
	}

	if cfg.JWTAccessSecret != access {
		t.Error("JWT access secret was not loaded correctly")
	}
	if cfg.JWTRefreshSecret != refresh {
		t.Error("JWT refresh secret was not loaded correctly")
	}
}

func TestLoadRejectsIncompleteSecrets(t *testing.T) {
	clearConfigEnv(t)
	t.Setenv("JWT_ACCESS_SECRET", "0123456789abcdef0123456789abcdef")

	if _, err := Load(); err == nil {
		t.Fatal("Load() accepted an incomplete JWT secret configuration")
	}
}

func TestLoadRejectsShortSecrets(t *testing.T) {
	clearConfigEnv(t)
	t.Setenv("JWT_ACCESS_SECRET", "short-access-secret")
	t.Setenv("JWT_REFRESH_SECRET", "short-refresh-secret")

	if _, err := Load(); err == nil {
		t.Fatal("Load() accepted short JWT secrets")
	}
}

func TestLoadRejectsIdenticalSecrets(t *testing.T) {
	clearConfigEnv(t)

	secret := "0123456789abcdef0123456789abcdef"
	t.Setenv("JWT_ACCESS_SECRET", secret)
	t.Setenv("JWT_REFRESH_SECRET", secret)

	if _, err := Load(); err == nil {
		t.Fatal("Load() accepted identical JWT secrets")
	}
}

func TestLoadRejectsInvalidTokenTTL(t *testing.T) {
	clearConfigEnv(t)
	t.Setenv("ACCESS_TOKEN_TTL_MINUTES", "0")

	if _, err := Load(); err == nil {
		t.Fatal("Load() accepted a zero access token lifetime")
	}
}

func TestLoadScyllaCloudSettings(t *testing.T) {
	clearConfigEnv(t)
	t.Setenv("SCYLLA_HOSTS", "node-1.example, node-2.example")
	t.Setenv("SCYLLA_DC", "AWS_AP_SOUTHEAST_1")
	t.Setenv("SCYLLA_USER", "scylla")
	t.Setenv("SCYLLA_PASS", "pass word")
	t.Setenv("SCYLLA_TLS", "true")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() returned error: %v", err)
	}
	if len(cfg.ScyllaHosts) != 2 || cfg.ScyllaHosts[1] != "node-2.example" {
		t.Errorf("ScyllaHosts = %v", cfg.ScyllaHosts)
	}
	if cfg.ScyllaDC != "AWS_AP_SOUTHEAST_1" || cfg.ScyllaUsername != "scylla" || cfg.ScyllaPassword != "pass word" || !cfg.ScyllaTLS {
		t.Errorf("cloud settings not loaded: dc=%q user=%q tls=%v", cfg.ScyllaDC, cfg.ScyllaUsername, cfg.ScyllaTLS)
	}
	if cfg.ScyllaConnectRetries != 5 || cfg.ScyllaConnectRetryDelay != 3*time.Second {
		t.Errorf("retry defaults = %d / %v, want 5 / 3s", cfg.ScyllaConnectRetries, cfg.ScyllaConnectRetryDelay)
	}
}

func TestLoadScyllaLegacyCredentialNames(t *testing.T) {
	clearConfigEnv(t)
	t.Setenv("SCYLLA_USERNAME", "legacy")
	t.Setenv("SCYLLA_PASSWORD", "legacy-pass")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() returned error: %v", err)
	}
	if cfg.ScyllaUsername != "legacy" || cfg.ScyllaPassword != "legacy-pass" || cfg.ScyllaDC != "" {
		t.Errorf("legacy credentials not used: user=%q dc=%q", cfg.ScyllaUsername, cfg.ScyllaDC)
	}
}

func TestLoadRejectsInvalidScyllaRetryAndTLS(t *testing.T) {
	for key, value := range map[string]string{"SCYLLA_TLS": "maybe", "SCYLLA_CONNECT_RETRIES": "0", "SCYLLA_CONNECT_RETRY_DELAY": "soon"} {
		t.Run(key, func(t *testing.T) {
			clearConfigEnv(t)
			t.Setenv(key, value)
			if _, err := Load(); err == nil {
				t.Fatalf("Load() accepted %s=%q", key, value)
			}
		})
	}
}
