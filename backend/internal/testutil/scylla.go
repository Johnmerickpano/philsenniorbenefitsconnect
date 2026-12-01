// Package testutil holds helpers shared by integration tests.
package testutil

import (
	"fmt"
	"os"
	"strings"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
)

// DefaultTestKeyspace is used when PSBC_TEST_KEYSPACE is not set.
const DefaultTestKeyspace = "psbc_test"

// IntegrationConfig loads configuration for integration tests and points it at
// a dedicated test keyspace, so tests can never write rows into the live
// keyspace. Prepare it once with:
//
//	migrate.ps1 -Keyspace psbc_test
func IntegrationConfig() (config.Config, error) {
	cfg, err := config.Load()
	if err != nil {
		return config.Config{}, err
	}

	keyspace := strings.TrimSpace(os.Getenv("PSBC_TEST_KEYSPACE"))
	if keyspace == "" {
		keyspace = DefaultTestKeyspace
	}

	live := strings.TrimSpace(os.Getenv("SCYLLA_KEYSPACE"))
	if live == "" {
		live = "psbc"
	}
	if keyspace == live || keyspace == "psbc" {
		return config.Config{}, fmt.Errorf("refusing to run integration tests against live keyspace %q", keyspace)
	}

	cfg.ScyllaKeyspace = keyspace
	return cfg, nil
}
