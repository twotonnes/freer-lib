#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define compose-eval (make-base-eval))
@interaction-eval[#:eval compose-eval (require freer-lib racket/list)]
@interaction-eval[#:eval compose-eval (define list-t (traversal (lambda (s) s) (lambda (vs s) vs)))]
@interaction-eval[#:eval compose-eval (define left (lens first (lambda (nv s) (list-set s 0 nv))))]
@interaction-eval[#:eval compose-eval (struct none () #:transparent)]
@interaction-eval[#:eval compose-eval (struct some (value) #:transparent)]
@interaction-eval[#:eval compose-eval (define some-prism (prism (lambda (s) (if (some? s) (some-value s) no-match)) (lambda (v) (some v))))]
@interaction-eval[#:eval compose-eval (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))]

@title{Generic Optic Composition}

@defmodule[freer-lib/src/compose/main]

This module provides generic optic composition.

@defproc[(compose-optics [inner any/c] [outer any/c]) any/c]{
  Composes any two optics and applies the outer one first. It dispatches on
  the types of both arguments and calls the composition operation for that
  pair, covering all sixteen ordered pairs of the lens, iso, prism and
  traversal types. Passing a value that is not an optic is misuse of the API
  and raises an exception.

  @examples[#:eval compose-eval
    (foci-t (compose-optics list-t list-t) '((1 2) (3 4)))
    (foci-t (compose-optics left some-prism) (some '(1 2)))
    (view-l (compose-optics double left) '(3 4))
  ]
}
