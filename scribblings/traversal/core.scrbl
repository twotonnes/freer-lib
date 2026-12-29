#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define trav-eval (make-base-eval))
@interaction-eval[#:eval trav-eval (require freer-lib racket/list)]
@interaction-eval[#:eval trav-eval (define list-t (traversal (lambda (s) s) (lambda (vs s) vs)))]
@interaction-eval[#:eval trav-eval (define left (lens first (lambda (nv s) (list-set s 0 nv))))]
@interaction-eval[#:eval trav-eval (struct none () #:transparent)]
@interaction-eval[#:eval trav-eval (struct some (value) #:transparent)]
@interaction-eval[#:eval trav-eval (define some-prism (prism (lambda (s) (if (some? s) (some-value s) no-match)) (lambda (v) (some v))))]
@interaction-eval[#:eval trav-eval (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))]

@title{Core Traversals}

@defmodule[freer-lib/src/traversal/main]

This module provides the core traversal abstraction, a composable pair of
@emph{foci} and @emph{rebuild} functions that focuses on zero or more values
inside a data structure.

A traversal views all its foci as a list with @racket[foci-t], rebuilds with
a list of new values through @racket[rebuild-t], and modifies through
@racket[over-t] and @racket[set-t]. With no foci, modifying returns the
structure unchanged.

@defstruct[traversal ([foci procedure?] [rebuild procedure?]) #:transparent]{
  A first-class traversal value pairing a foci function and a rebuild
  function.

  @itemlist[
    @item{@racket[foci]: A procedure @racket[(-> structure? (listof any/c))]
          that returns the focused values as a list, in a fixed order.}
    @item{@racket[rebuild]: A procedure
          @racket[(-> (listof any/c) structure? structure?)] that takes the
          new values first and the structure last, one value per focus, and
          returns the rebuilt structure.}
  ]

  @examples[#:eval trav-eval
    (define list-t (traversal (lambda (s) s) (lambda (vs s) vs)))
    list-t
  ]
}

@defproc[(foci-t [t traversal?] [structure any/c]) (listof any/c)]{
  Returns the list of focused values, in the order the foci function returns
  them, and the empty list when nothing is focused.

  @examples[#:eval trav-eval
    (foci-t list-t '(1 2 3))
    (foci-t list-t '())
  ]
}

@defproc[(rebuild-t [t traversal?] [vs (listof any/c)] [structure any/c]) any/c]{
  Rebuilds the structure with the list of new values, one per focus. Passing
  a list whose length differs from the number of foci is misuse of the API.

  @examples[#:eval trav-eval
    (rebuild-t list-t '(4 5 6) '(1 2 3))
  ]
}

@defproc[(over-t [t traversal?] [update-fn procedure?] [structure any/c]) any/c]{
  Applies @racket[update-fn] to each focused value and rebuilds with the
  results. Returns the structure unchanged when nothing is focused.

  @examples[#:eval trav-eval
    (over-t list-t add1 '(1 2 3))
    (over-t list-t add1 '())
  ]
}

@defproc[(set-t [t traversal?] [new-value any/c] [structure any/c]) any/c]{
  Replaces every focused value with @racket[new-value]. Returns the structure
  unchanged when nothing is focused.

  @examples[#:eval trav-eval
    (set-t list-t 0 '(1 2 3))
  ]
}

@defproc[(compose-traversal [inner traversal?] [outer traversal?]) traversal?]{
  Composes an inner traversal with an outer traversal and applies the outer
  one first. The result focuses the inner foci of each outer focus, in order,
  and rebuilds through both parts.

  @examples[#:eval trav-eval
    (define tt (compose-traversal list-t list-t))
    (foci-t tt '((1 2) (3 4)))
    (rebuild-t tt '(9 8 7 6) '((1 2) (3 4)))
  ]
}

@defform[(traversal-compose t1 t2 ...)]{
  Composes two or more traversals. The chain applies @racket[t1] first: the
  first traversal is the outermost, and each later traversal focuses inside
  the values the previous one reaches.

  @examples[#:eval trav-eval
    (define chained (traversal-compose list-t list-t list-t))
    (foci-t chained '(((1 2)) ((3 4))))
  ]
}

@defproc[(compose-lens-traversal [inner lens?] [outer traversal?]) traversal?]{
  Composes an inner lens with an outer traversal. Each outer focus is viewed
  through the lens and rebuilt back through it.

  @examples[#:eval trav-eval
    (define lt (compose-lens-traversal left list-t))
    (foci-t lt '((1 2) (3 4)))
  ]
}

@defproc[(compose-traversal-lens [inner traversal?] [outer lens?]) traversal?]{
  Composes an inner traversal with an outer lens. The lens views the
  structure first, and the traversal focuses inside the view.

  @examples[#:eval trav-eval
    (define tl (compose-traversal-lens list-t left))
    (foci-t tl '((1 2 3) x))
  ]
}

@defproc[(compose-prism-traversal [inner prism?] [outer traversal?]) traversal?]{
  Composes an inner prism with an outer traversal. An outer focus that does
  not match contributes no foci and stays unchanged on rebuild.

  @examples[#:eval trav-eval
    (define pt (compose-prism-traversal some-prism list-t))
    (foci-t pt (list (some 1) (none) (some 3)))
  ]
}

@defproc[(compose-traversal-prism [inner traversal?] [outer prism?]) traversal?]{
  Composes an inner traversal with an outer prism. When the prism does not
  match, the result has zero foci and modifying returns the structure
  unchanged.

  @examples[#:eval trav-eval
    (define tp (compose-traversal-prism list-t some-prism))
    (foci-t tp (some '(1 2 3)))
    (foci-t tp (none))
  ]
}

@defproc[(compose-iso-traversal [inner iso?] [outer traversal?]) traversal?]{
  Composes an inner iso with an outer traversal. The iso converts each focus
  toward the traversal and back.

  @examples[#:eval trav-eval
    (define it (compose-iso-traversal double list-t))
    (foci-t it '(1 2 3))
  ]
}

@defproc[(compose-traversal-iso [inner traversal?] [outer iso?]) traversal?]{
  Composes an inner traversal with an outer iso. The iso converts the
  structure first, and the traversal focuses inside the converted value.

  @examples[#:eval trav-eval
    (define vector-list (iso vector->list list->vector))
    (define ti (compose-traversal-iso list-t vector-list))
    (foci-t ti '#(1 2 3))
  ]
}

@defproc[(compose-lens-prism [inner lens?] [outer prism?]) traversal?]{
  Composes an inner lens with an outer prism. The result is a traversal that
  focuses zero or one value: when the prism does not match, viewing returns
  the empty list and modifying returns the structure unchanged. It has no
  review operation, because the lens side needs an existing structure to
  write into.

  @examples[#:eval trav-eval
    (define lp (compose-lens-prism left some-prism))
    (foci-t lp (some '(1 2)))
    (foci-t lp (none))
  ]
}

@defproc[(compose-prism-lens [inner prism?] [outer lens?]) traversal?]{
  Composes an inner prism with an outer lens, with the parts swapped relative
  to @racket[compose-lens-prism].

  @examples[#:eval trav-eval
    (define pl (compose-prism-lens some-prism left))
    (foci-t pl (list (some 5) 'x))
    (foci-t pl (list '(1 2) 'x))
  ]
}
