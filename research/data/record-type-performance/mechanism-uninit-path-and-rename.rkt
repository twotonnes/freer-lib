#lang racket/base
;; Diag 13: where does the chaperone FIRST appear in the tuple path?
;; The property-maker hook lets me inspect the uninitialized tuple descriptor.
(require racket/list rebellion/type/tuple rebellion/type/tuple/base
         rebellion/type/struct)

;; rename-of-chaperone semantics
(define ch (chaperone-procedure (lambda (x) x) (lambda (v) v)))
(printf "rename of chaperone is chaperone? ~a~n" (chaperone? (procedure-rename ch 'x)))

;; tuple with an inspecting property-maker
(define seen-tuple #f)
(define td-inspect
  (make-tuple-implementation (tuple-type 'tinspect (list 'p 'q))
                             #:property-maker
                             (λ (d) (set! seen-tuple d) '())))
(printf "uninitialized tuple descriptor: chaperone? ~a~n" (chaperone? seen-tuple))
(printf "its accessor (via internal getter): chaperone? ~a~n"
        (chaperone? (tuple-descriptor-accessor seen-tuple)))
(printf "final tuple accessor: chaperone? ~a~n"
        (chaperone? (tuple-descriptor-accessor td-inspect)))

;; the SAME inspection through the struct layer, from my module
(define seen-struct #f)
(define sd2 (make-struct-implementation #:name 'mstruct2 #:immutable-fields 2
                                        #:property-maker
                                        (λ (d) (set! seen-struct d) '())))
(printf "uninitialized struct descriptor: chaperone? ~a~n" (chaperone? seen-struct))
(printf "its accessor via exported getter: chaperone? ~a~n"
        (chaperone? (struct-descriptor-accessor seen-struct)))
