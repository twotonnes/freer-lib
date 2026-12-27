#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define iso-eval (make-base-eval))
@interaction-eval[#:eval iso-eval (require freer-lib)]

@title{Core Isos}

@defmodule[freer-lib/src/iso/main]

This module provides the core iso abstraction — a composable pair of
@emph{to} and @emph{from} functions that convert values between two
representations, each the other's inverse.

An iso converts a value with @racket[iso-to], converts it back with
@racket[iso-from], and turns into a lens with @racket[iso->lens].

@defstruct[iso ([to-proc procedure?] [from-proc procedure?])]{
  A first-class iso value pairing two inverse conversion functions. The
  structure type is opaque: build values with @racket[iso] and take them
  apart only through @racket[iso-to] and @racket[iso-from].

  @itemlist[
    @item{@racket[to-proc]: A procedure @racket[(-> any/c any/c)] that converts
          a value to the other representation.}
    @item{@racket[from-proc]: A procedure @racket[(-> any/c any/c)] that converts
          a value back, inverting @racket[to-proc].}
  ]

  @examples[#:eval iso-eval
    (define double
      (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    double
  ]
}

@defproc[(iso-to [i iso?] [d any/c]) any/c]{
  Converts @racket[d] to the other representation with the iso's
  @racket[to-proc] function.

  @examples[#:eval iso-eval
    (define double
      (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (iso-to double 3)
  ]
}

@defproc[(iso-from [i iso?] [d any/c]) any/c]{
  Converts @racket[d] back with the iso's @racket[from-proc] function,
  inverting @racket[iso-to].

  @examples[#:eval iso-eval
    (define double
      (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (iso-from double 6)
    (iso-from double (iso-to double 5))
  ]
}

@defproc[(iso->lens [i iso?]) lens?]{
  Turns the iso into a lens. Viewing applies @racket[iso-to]. Setting applies
  @racket[iso-from] to the new value and ignores the old structure, because an
  iso converts in both directions.

  @examples[#:eval iso-eval
    (define double
      (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (define double-lens (iso->lens double))
    (view-l double-lens 3)
    (set-l double-lens 8 'ignored-structure)
  ]
}
