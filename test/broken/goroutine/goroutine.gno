// Package goroutine starts a goroutine, which Gno does not support.
package goroutine

func Start(f func()) {
	go f()
}
