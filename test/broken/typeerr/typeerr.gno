// Package typeerr fails the type check.
package typeerr

func Value() int {
	var x int = "not a number"
	return x
}
