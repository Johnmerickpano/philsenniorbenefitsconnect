package proxy

import (
	"strings"
	"testing"
)

func TestFileTypeUsesTheBytes(t *testing.T) {
	cases := []struct {
		name string
		data string
		want string
		ok   bool
	}{
		{"photo.jpg", "\xFF\xD8\xFF\xE0rest", "image/jpeg", true},
		{"scan.png", "\x89PNG\r\n\x1a\nrest", "image/png", true},
		{"cert.pdf", "%PDF-1.7 rest", "application/pdf", true},
		{"letter.docx", "PK\x03\x04rest", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", true},
		{"letter.doc", "\xD0\xCF\x11\xE0rest", "application/msword", true},
		{"fake.pdf", "<html>not a pdf</html>", "", false}, // the name alone is not enough
		{"archive.zip", "PK\x03\x04rest", "", false},      // a zip is only accepted as .docx
		{"script.exe", "MZ\x90\x00", "", false},
	}
	for _, tc := range cases {
		got, ok := fileType(tc.name, []byte(tc.data))
		if got != tc.want || ok != tc.ok {
			t.Errorf("fileType(%q) = %q, %v; want %q, %v", tc.name, got, ok, tc.want, tc.ok)
		}
	}
}

func TestCleanFileName(t *testing.T) {
	if got := cleanFileName(`C:\Users\x\..\med "cert".pdf`); got != "med cert.pdf" {
		t.Errorf("got %q", got)
	}
	if got := cleanFileName("../../etc/passwd"); got != "passwd" {
		t.Errorf("got %q", got)
	}
	if got := cleanFileName(""); got != "document" {
		t.Errorf("got %q", got)
	}
	if got := cleanFileName(strings.Repeat("a", 200) + ".jpg"); len(got) != 80 || !strings.HasSuffix(got, ".jpg") {
		t.Errorf("long name kept %d characters: %q", len(got), got)
	}
}

func TestRequirementsAreOSCAsEight(t *testing.T) {
	keys := []string{"doc_med", "doc_letter", "doc_body_photo", "doc_photo", "doc_osca_id", "doc_id",
		"doc_relationship", "doc_barangay"}
	if len(Requirements) != len(keys) {
		t.Fatalf("%d requirements, want %d", len(Requirements), len(keys))
	}
	for i, k := range keys {
		if Requirements[i].Key != k {
			t.Errorf("requirement %d is %s, want %s", i+1, Requirements[i].Key, k)
		}
		if Requirements[i].Required != (k != "doc_barangay") {
			t.Errorf("%s required = %v", k, Requirements[i].Required)
		}
	}
}

func TestDocumentCheck(t *testing.T) {
	all := func(review string) []File {
		var files []File
		for _, r := range Requirements {
			if r.Required {
				files = append(files, File{DocKey: r.Key, Review: review})
			}
		}
		return files
	}
	if c := DocumentCheck(nil); c.Level != CheckBlock || !strings.Contains(c.Message, "Not yet uploaded") {
		t.Errorf("no files: %+v", c)
	}
	if c := DocumentCheck(all(FileUploaded)); c.Level != CheckBlock || !strings.Contains(c.Message, "Accept or reject") {
		t.Errorf("waiting files: %+v", c)
	}
	if c := DocumentCheck(all(FileAccepted)); c.Level != CheckOK {
		t.Errorf("all accepted: %+v", c)
	}
	// A rejected file needs a new upload; an accepted one next to it is enough.
	rejected := append(all(FileAccepted)[1:], File{DocKey: "doc_med", Review: FileRejected})
	if c := DocumentCheck(rejected); c.Level != CheckBlock || !strings.Contains(c.Message, "Medical certificate") {
		t.Errorf("medical rejected: %+v", c)
	}
	// The optional barangay certification still has to be reviewed once uploaded.
	extra := append(all(FileAccepted), File{DocKey: "doc_barangay", Review: FileUploaded})
	if c := DocumentCheck(extra); c.Level != CheckBlock {
		t.Errorf("barangay waiting: %+v", c)
	}
}
