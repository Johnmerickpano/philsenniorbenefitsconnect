package database

import (
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/gocql/gocql"
)

func baseConfig() config.Config {
	return config.Config{
		ScyllaHosts:          []string{"node-1.example", "node-2.example"},
		ScyllaPort:           9042,
		ScyllaKeyspace:       "psbc",
		ScyllaConnectTimeout: 5 * time.Second,
		ScyllaNumConns:       2,
	}
}

func TestClusterConfigCloudModeIsDatacenterAware(t *testing.T) {
	cfg := baseConfig()
	cfg.ScyllaDC = "AWS_AP_SOUTHEAST_1"
	cfg.ScyllaUsername, cfg.ScyllaPassword = "scylla", "s3cret-pass"

	cluster, err := NewClusterConfig(cfg)
	if err != nil {
		t.Fatalf("NewClusterConfig: %v", err)
	}
	if cluster.PoolConfig.HostSelectionPolicy == nil {
		t.Fatal("cloud mode must set a datacenter-aware host selection policy")
	}
	if cluster.Consistency != gocql.LocalQuorum || cluster.SerialConsistency != gocql.LocalSerial {
		t.Fatalf("consistency = %v / %v, want LOCAL_QUORUM / LOCAL_SERIAL", cluster.Consistency, cluster.SerialConsistency)
	}
	auth, ok := cluster.Authenticator.(gocql.PasswordAuthenticator)
	if !ok || auth.Username != "scylla" || auth.Password != "s3cret-pass" {
		t.Fatalf("authenticator = %#v, want the configured credentials", cluster.Authenticator)
	}
	if cluster.SslOpts != nil {
		t.Fatal("TLS must stay off unless SCYLLA_TLS is set")
	}
}

func TestClusterConfigLocalModeKeepsDefaults(t *testing.T) {
	cfg := baseConfig()
	cfg.ScyllaHosts = []string{"127.0.0.1"}
	cfg.ScyllaPinHost = true

	cluster, err := NewClusterConfig(cfg)
	if err != nil {
		t.Fatalf("NewClusterConfig: %v", err)
	}
	if cluster.PoolConfig.HostSelectionPolicy != nil {
		t.Fatal("local mode must keep the driver's default host selection")
	}
	if cluster.Consistency != gocql.NewCluster().Consistency {
		t.Fatalf("local mode changed the default consistency to %v", cluster.Consistency)
	}
	if !cluster.DisableInitialHostLookup || cluster.AddressTranslator == nil || cluster.Authenticator != nil {
		t.Fatal("local Docker mode should pin the host and use no authentication")
	}
}

func TestClusterConfigTLS(t *testing.T) {
	cfg := baseConfig()
	cfg.ScyllaDC = "AWS_AP_SOUTHEAST_1"
	cfg.ScyllaTLS = true
	cluster, err := NewClusterConfig(cfg)
	if err != nil {
		t.Fatalf("NewClusterConfig: %v", err)
	}
	if cluster.SslOpts == nil {
		t.Fatal("SCYLLA_TLS=true must enable TLS")
	}
}

func TestClusterConfigRejectsBadSettings(t *testing.T) {
	cfg := baseConfig()
	cfg.ScyllaUsername = "scylla" // password missing
	if _, err := NewClusterConfig(cfg); err == nil {
		t.Fatal("expected an error when only the username is set")
	}
	cfg = baseConfig()
	cfg.ScyllaHosts = nil
	if _, err := NewClusterConfig(cfg); err == nil {
		t.Fatal("expected an error without hosts")
	}
}

func TestDescribeNeverIncludesThePassword(t *testing.T) {
	cfg := baseConfig()
	cfg.ScyllaDC = "AWS_AP_SOUTHEAST_1"
	cfg.ScyllaUsername, cfg.ScyllaPassword = "scylla", "s3cret-pass"
	cfg.ScyllaTLS = true

	got := Describe(cfg)
	for _, want := range []string{"node-1.example,node-2.example", "keyspace=psbc", "dc=AWS_AP_SOUTHEAST_1", "auth=on", "tls=on"} {
		if !strings.Contains(got, want) {
			t.Errorf("Describe() = %q, missing %q", got, want)
		}
	}
	if strings.Contains(got, "s3cret-pass") || strings.Contains(failureHint(cfg), "s3cret-pass") {
		t.Fatal("connection logs must never contain the password")
	}
}
