#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define iso-eval (make-base-eval))
@interaction-eval[#:eval iso-eval (require freer-lib racket/list)]

@title{Core Isos}

@defmodule[freer-lib/src/iso/main]

This module provides the core iso abstraction — a composable pair of
@emph{to} and @emph{from} functions that convert values between two
representations, each the other's inverse.

An iso converts a value with @racket[iso-to], converts it back with
@racket[iso-from], and turns into a lens with @racket[iso->lens].

@defstruct[iso ([to-proc procedure?] [from-proc procedure?]) #:transparent]{
  A first-class iso value pairing two inverse conversion functions. The
  structure type is transparent, so generic composition can dispatch on it
  (see @racket[compose-optics]).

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

@defproc[(compose-lens-iso [inner lens?] [outer iso?]) lens?]{
  Composes an inner lens with an outer iso and applies the outer one first.
  The iso converts the structure, the lens views and sets inside the
  converted value, and the iso converts back.

  @examples[#:eval iso-eval
    (define vector-list (iso vector->list list->vector))
    (define left (lens first (lambda (nv s) (list-set s 0 nv))))
    (define li (compose-lens-iso left vector-list))
    (view-l li '#(1 2))
    (set-l li 9 '#(1 2))
  ]
}

@defproc[(compose-iso-lens [inner iso?] [outer lens?]) lens?]{
  Composes an inner iso with an outer lens. The lens views the structure
  first, and the iso converts the focused value.

  @examples[#:eval iso-eval
    (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (define left (lens first (lambda (nv s) (list-set s 0 nv))))
    (define il (compose-iso-lens double left))
    (view-l il '(3 4))
    (set-l il 10 '(3 4))
  ]
}

@defproc[(compose-iso [inner iso?] [outer iso?]) iso?]{
  Composes two isos and applies the outer one first. The result converts
  through the outer iso and then the inner one, and back through the inner
  one and then the outer one.

  @examples[#:eval iso-eval
    (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (define ii (compose-iso double (iso add1 sub1)))
    (iso-to ii 3)
    (iso-from ii (iso-to ii 3))
  ]
}
