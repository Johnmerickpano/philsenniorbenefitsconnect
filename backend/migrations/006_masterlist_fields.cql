-- 006_masterlist_fields: OSCA masterlist columns, barangay reference list, NCSC lookup
-- Reconstructed on 2026-11-27 from the live schema (the original file was not committed).

ALTER TABLE psbc.beneficiaries_by_id ADD (
  benefit_status text,
  city_municipality text,
  civil_status text,
  ncsc_reg_no text,
  province text,
  region text
);

-- Barangay reference data (not demo data): the 47 barangays of Oroquieta City.
CREATE TABLE IF NOT EXISTS psbc.barangays_by_city (
  city_code text,
  barangay_code text,
  barangay_name text,
  psgc_code text,
  sort_order int,
  PRIMARY KEY ((city_code), barangay_code)
) WITH CLUSTERING ORDER BY (barangay_code ASC);

INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'apil', 'Apil', 1);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'binuangan', 'Binuangan', 2);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'bolibol', 'Bolibol', 3);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'buenavista', 'Buenavista', 4);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'bunga', 'Bunga', 5);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'buntawan', 'Buntawan', 6);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'burgos', 'Burgos', 7);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'canubay', 'Canubay', 8);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'ciriaco-c-pastrano', 'Ciriaco C. Pastrano', 9);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'clarin-settlement', 'Clarin Settlement', 10);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dolipos-alto', 'Dolipos Alto', 11);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dolipos-bajo', 'Dolipos Bajo', 12);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dulapo', 'Dulapo', 13);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dullan-norte', 'Dullan Norte', 14);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dullan-sur', 'Dullan Sur', 15);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'lamac-lower', 'Lamac Lower', 16);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'lamac-upper', 'Lamac Upper', 17);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-lower', 'Langcangan Lower', 18);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-proper', 'Langcangan Proper', 19);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-upper', 'Langcangan Upper', 20);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'layawan', 'Layawan', 21);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'loboc-lower', 'Loboc Lower', 22);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'loboc-upper', 'Loboc Upper', 23);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'malindang', 'Malindang', 24);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'mialen', 'Mialen', 25);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'mobod', 'Mobod', 26);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'paypayan', 'Paypayan', 27);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'pines', 'Pines', 28);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'poblacion-i', 'Poblacion I', 29);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'poblacion-ii', 'Poblacion II', 30);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'rizal-lower', 'Rizal Lower', 31);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'rizal-upper', 'Rizal Upper', 32);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'san-vicente-alto', 'San Vicente Alto', 33);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'san-vicente-bajo', 'San Vicente Bajo', 34);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'sebucal', 'Sebucal', 35);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'senote', 'Senote', 36);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'taboc-norte', 'Taboc Norte', 37);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'taboc-sur', 'Taboc Sur', 38);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'talairon', 'Talairon', 39);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'talic', 'Talic', 40);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tipan', 'Tipan', 41);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'toliyok', 'Toliyok', 42);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-alto', 'Tuyabang Alto', 43);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-bajo', 'Tuyabang Bajo', 44);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-proper', 'Tuyabang Proper', 45);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'victoria', 'Victoria', 46);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'villaflor', 'Villaflor', 47);

-- NCSC registration number lookup / uniqueness.
CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_ncsc (
  ncsc_reg_no text,
  beneficiary_id uuid,
  osca_id text,
  record_status text,
  PRIMARY KEY ((ncsc_reg_no), beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);
