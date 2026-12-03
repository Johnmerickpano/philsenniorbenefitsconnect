package database

import (
	"context"
	"fmt"
	"log"
	"net"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/gocql/gocql"
)

// NewClusterConfig builds the driver configuration.
//
// Two modes, chosen by SCYLLA_DC:
//   - Cloud (SCYLLA_DC set, e.g. ScyllaDB Cloud): token-aware, datacenter-aware
//     load balancing with SCYLLA_DC as the local datacenter, LOCAL_QUORUM reads
//     and writes, LOCAL_SERIAL for lightweight transactions.
//   - Local Docker (SCYLLA_DC empty): the driver defaults used during development.
func NewClusterConfig(cfg config.Config) (*gocql.ClusterConfig, error) {
	if len(cfg.ScyllaHosts) == 0 {
		return nil, fmt.Errorf("no ScyllaDB hosts configured (SCYLLA_HOSTS)")
	}
	if cfg.ScyllaKeyspace == "" {
		return nil, fmt.Errorf("ScyllaDB keyspace is required (SCYLLA_KEYSPACE)")
	}
	if (cfg.ScyllaUsername == "") != (cfg.ScyllaPassword == "") {
		return nil, fmt.Errorf("SCYLLA_USER and SCYLLA_PASS must be set together")
	}

	cluster := gocql.NewCluster(cfg.ScyllaHosts...)
	cluster.Port = cfg.ScyllaPort
	cluster.Keyspace = cfg.ScyllaKeyspace
	cluster.Timeout = cfg.ScyllaConnectTimeout
	cluster.ConnectTimeout = cfg.ScyllaConnectTimeout
	cluster.NumConns = cfg.ScyllaNumConns

	if cfg.ScyllaDC != "" {
		cluster.PoolConfig.HostSelectionPolicy = gocql.TokenAwareHostPolicy(gocql.DCAwareRoundRobinPolicy(cfg.ScyllaDC))
		cluster.Consistency = gocql.LocalQuorum
		cluster.SerialConsistency = gocql.LocalSerial
	}

	// Local development against Scylla in Docker: the node advertises its
	// container IP, which the host cannot reach. Pin every connection to the
	// configured address instead (single-node dev only; never with ScyllaDB Cloud).
	if cfg.ScyllaPinHost {
		pinned := cfg.ScyllaHosts[0]
		cluster.DisableInitialHostLookup = true
		cluster.AddressTranslator = gocql.AddressTranslatorFunc(func(_ net.IP, port int) (net.IP, int) {
			ips, err := net.LookupIP(pinned)
			if err != nil || len(ips) == 0 {
				return net.ParseIP(pinned), cfg.ScyllaPort
			}
			return ips[0], cfg.ScyllaPort
		})
	}

	if cfg.ScyllaUsername != "" {
		cluster.Authenticator = gocql.PasswordAuthenticator{
			Username: cfg.ScyllaUsername,
			Password: cfg.ScyllaPassword,
		}
	}

	if cfg.ScyllaTLS {
		// Nodes are addressed by IP, so the certificate's host name is not checked;
		// the connection is still encrypted, and SCYLLA_CA_FILE pins the CA when set.
		cluster.SslOpts = &gocql.SslOptions{CaPath: cfg.ScyllaCAFile, EnableHostVerification: false}
	}

	return cluster, nil
}

// NewScyllaSession creates a connection session to ScyllaDB.
func NewScyllaSession(cfg config.Config) (*gocql.Session, error) {
	cluster, err := NewClusterConfig(cfg)
	if err != nil {
		return nil, err
	}
	session, err := cluster.CreateSession()
	if err != nil {
		return nil, fmt.Errorf("connect to ScyllaDB: %w", err)
	}
	return session, nil
}

// ConnectWithRetry opens a session and checks it with Ping, retrying with a
// growing delay (capped at 30s). Each failure is logged with the target and a
// hint; credentials are never logged.
func ConnectWithRetry(cfg config.Config) (*gocql.Session, error) {
	attempts := max(cfg.ScyllaConnectRetries, 1)
	delay := cfg.ScyllaConnectRetryDelay
	target := Describe(cfg)

	var lastErr error
	for attempt := 1; attempt <= attempts; attempt++ {
		log.Printf("ScyllaDB: connecting to %s (attempt %d/%d)", target, attempt, attempts)
		session, err := NewScyllaSession(cfg)
		if err == nil {
			ctx, cancel := context.WithTimeout(context.Background(), cfg.ScyllaConnectTimeout)
			err = Ping(ctx, session)
			cancel()
			if err == nil {
				return session, nil
			}
			session.Close()
		}
		lastErr = err
		log.Printf("ScyllaDB: attempt %d/%d failed: %v", attempt, attempts, err)
		if attempt < attempts {
			log.Printf("ScyllaDB: retrying in %s", delay)
			time.Sleep(delay)
			delay = min(delay*2, 30*time.Second)
		}
	}

	return nil, fmt.Errorf("could not connect to ScyllaDB at %s after %d attempts: %w\n%s",
		target, attempts, lastErr, failureHint(cfg))
}

// Describe returns a log-safe summary of the connection target (no credentials).
func Describe(cfg config.Config) string {
	parts := []string{
		fmt.Sprintf("hosts=%s port=%d keyspace=%s", strings.Join(cfg.ScyllaHosts, ","), cfg.ScyllaPort, cfg.ScyllaKeyspace),
	}
	if cfg.ScyllaDC != "" {
		parts = append(parts, "dc="+cfg.ScyllaDC)
	}
	if cfg.ScyllaUsername != "" {
		parts = append(parts, "auth=on")
	}
	if cfg.ScyllaTLS {
		parts = append(parts, "tls=on")
	}
	return strings.Join(parts, " ")
}

func failureHint(cfg config.Config) string {
	if cfg.ScyllaDC == "" {
		return "Hint: local mode. Is Docker running? Start the database with: docker compose up -d"
	}
	return "Hint (ScyllaDB Cloud): check that this server's public IP is in the cluster's allowed IPs, " +
		"that SCYLLA_HOSTS, SCYLLA_USER and SCYLLA_PASS match the Connect tab, that SCYLLA_DC is the exact " +
		"datacenter name, and that schema.cql has created the keyspace " + cfg.ScyllaKeyspace + "."
}

// Ping checks whether the ScyllaDB session can execute a query.
func Ping(ctx context.Context, session *gocql.Session) error {
	if session == nil {
		return fmt.Errorf("ScyllaDB session is nil")
	}

	var releaseVersion string
	if err := session.Query(
		"SELECT release_version FROM system.local",
	).WithContext(ctx).Scan(&releaseVersion); err != nil {
		return fmt.Errorf("ScyllaDB health check failed: %w", err)
	}

	return nil
}
