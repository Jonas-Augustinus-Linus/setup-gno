// Package ok passes gno lint and gno test. Its import comes from the standard
// libraries under GNOROOT, so the test also proves GNOROOT is set up.
package ok

import "strings"

func Greet(name string) string {
	return "hello " + strings.ToLower(name)
}
