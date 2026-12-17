// Package builtin shadows a builtin name, which gno v1.9.0 refuses.
package builtin

func Count(items []string) int {
	len := 0
	for range items {
		len++
	}
	return len
}
