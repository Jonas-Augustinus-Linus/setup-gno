package ok

import "testing"

func TestGreet(t *testing.T) {
	if got := Greet("Gno"); got != "hello gno" {
		t.Errorf("Greet(Gno) = %q, want %q", got, "hello gno")
	}
}
