// Package crossing names its realm parameter rlm instead of cur, which gno
// refuses with an error located by a span.
package crossing

func Do(rlm realm) {}
