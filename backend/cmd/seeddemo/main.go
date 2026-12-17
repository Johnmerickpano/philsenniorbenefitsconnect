// Command seeddemo adds a few DEMO senior citizen records, so the senior app's
// "Check my record" lookup can be tried on a fresh server before OSCA staff
// have entered real records in the dashboard. The names are made up.
//
// Safe to run more than once: a record whose OSCA ID already exists is skipped.
// It reads the same ScyllaDB settings as the API (.env or the environment).
package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/registry"
)

// The OSCA ID and birth date are what you type in the app.
var demoRecords = []registry.RecordRequest{
	{OSCAID: "DEMO-0001", FirstName: "Juan", MiddleName: "Santos", LastName: "Dela Cruz", BirthDate: "1950-03-15", Sex: "MALE", BarangayCode: "apil"},
	{OSCAID: "DEMO-0002", FirstName: "Maria", MiddleName: "Reyes", LastName: "Santos", BirthDate: "1948-07-22", Sex: "FEMALE", BarangayCode: "binuangan"},
	{OSCAID: "DEMO-0003", FirstName: "Pedro", MiddleName: "Garcia", LastName: "Bautista", BirthDate: "1955-11-02", Sex: "MALE", BarangayCode: "bolibol"},
	{OSCAID: "DEMO-0004", FirstName: "Rosa", MiddleName: "Lim", LastName: "Mendoza", BirthDate: "1945-01-30", Sex: "FEMALE", BarangayCode: "apil"},
	{OSCAID: "DEMO-0005", FirstName: "Jose", MiddleName: "Cruz", LastName: "Ramos", BirthDate: "1952-09-09", Sex: "MALE", BarangayCode: "binuangan"},
}

func main() {
	config.LoadDotEnv(".env", "../.env")
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("load configuration: %v", err)
	}
	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		log.Fatalf("connect to ScyllaDB: %v", err)
	}
	defer session.Close()

	records, err := beneficiary.NewRepository(session)
	if err != nil {
		log.Fatalf("initialize repository: %v", err)
	}
	// Only Validate is used: it checks the form and fills in the barangay name.
	validator := registry.NewHandler(records, nil, nil, nil)

	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	added := 0
	for _, req := range demoRecords {
		record, problems := validator.Validate(ctx, req)
		if problems != nil {
			log.Fatalf("%s: %v (were the migrations applied?)", req.OSCAID, problems)
		}
		err := records.Create(ctx, record)
		switch {
		case errors.Is(err, beneficiary.ErrDuplicateOSCAID):
			fmt.Printf("skip   %s (already there)\n", req.OSCAID)
		case err != nil:
			log.Fatalf("%s: %v", req.OSCAID, err)
		default:
			added++
			fmt.Printf("added  %s  birth date %s  %s %s\n", req.OSCAID, req.BirthDate, req.FirstName, req.LastName)
		}
	}
	fmt.Printf("Done: %d demo record(s) added.\n", added)
}
