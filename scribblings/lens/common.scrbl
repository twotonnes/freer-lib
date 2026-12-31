#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define common-eval (make-base-eval))
@interaction-eval[#:eval common-eval (require freer-lib)]

@title{Common Lenses}

@defmodule[freer-lib/src/lens/common-lenses]

This module provides ready-made lenses for common Racket data structures,
built on top of @racketmodname[freer-lib/src/lens/lens].

@defproc[(hash-lens [key any/c]) lens?]{
  Returns a lens that focuses on the value associated with @racket[key] in a
  hash table. The @emph{get} side uses @racket[hash-ref] and the @emph{set}
  side uses @racket[hash-set], producing a new hash rather than mutating the
  original.

  @examples[#:eval common-eval
    (define db (hash 'name "Alice" 'age 30))

    (view-l (hash-lens 'name) db)
    (set-l  (hash-lens 'age)  31 db)
    (over-l (hash-lens 'age)  add1 db)
  ]
}

@defproc[(list-lens [pos exact-nonnegative-integer?]) lens?]{
  Returns a lens that focuses on the item at position @racket[pos] in a
  list. Positions count from zero. The @emph{get} side uses
  @racket[list-ref] and the @emph{set} side uses @racket[list-set],
  producing a new list rather than mutating the original.

  @examples[#:eval common-eval
    (define xs (list 1 2 3))

    (view-l (list-lens 1) xs)
    (set-l  (list-lens 1) 9 xs)
    (over-l (list-lens 0) add1 xs)
  ]
}

@defproc[(vector-lens [pos exact-nonnegative-integer?]) lens?]{
  Returns a lens that focuses on the item at position @racket[pos] in a
  vector. Positions count from zero. The @emph{get} side uses
  @racket[vector-ref]. The @emph{set} side copies the vector and writes the
  new value into the copy, so the original vector is never mutated.

  @examples[#:eval common-eval
    (define v (vector 1 2 3))

    (view-l (vector-lens 1) v)
    (set-l  (vector-lens 1) 9 v)
    (over-l (vector-lens 0) add1 v)
  ]
}

@defform[(struct-lens id field-id)]{
  Constructs a lens that focuses on @racket[field-id] within an instance of the
  struct @racket[id]. The accessor @racket[id-field-id] is used for @emph{get},
  and @racket[struct-copy] is used for @emph{set} so the original instance is
  never mutated.

  @examples[#:eval common-eval
    (struct point (x y) #:transparent)

    (define x-lens (struct-lens point x))
    (define y-lens (struct-lens point y))

    (define p (point 3 7))

    (view-l x-lens p)
    (set-l  y-lens 42 p)
    (over-l x-lens add1 p)
  ]
}
