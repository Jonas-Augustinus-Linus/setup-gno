// Package cur declares cur outside a crossing function's first parameter,
// which gno v1.9.0 refuses.
package cur

func Next(n int) int {
	cur := n + 1
	return cur
}
