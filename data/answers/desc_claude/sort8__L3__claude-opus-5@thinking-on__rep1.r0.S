/* call-id: 414642 */
/* void sort8(long n, long *a)
 *   Sorts each consecutive group of 8 longs of a[0..n-1] ascending, in place.
 *   n is a positive multiple of 8.
 *
 * Strategy: Batcher odd-even mergesort network for 8 elements (19 compare-
 * exchanges, branch-free via cmovg).  All 8 values of a group live in GPRs,
 * so there is exactly one load and one store per element.
 */

        .text

/* compare-exchange: \a = min(\a,\b), \b = max(\a,\b); \t is a scratch reg */
        .macro  CMPX a, b, t
        mov     \a, \t
        cmp     \b, \a
        cmovg   \b, \a
        cmovg   \t, \b
        .endm

        .globl  sort8
        .type   sort8, @function
sort8:
        push    %rbx
        push    %rbp

        test    %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lloop:
        /* load one group of 8 */
        mov     0(%rsi),  %rax          /* x0 */
        mov     8(%rsi),  %rcx          /* x1 */
        mov     16(%rsi), %rdx          /* x2 */
        mov     24(%rsi), %r8           /* x3 */
        mov     32(%rsi), %r9           /* x4 */
        mov     40(%rsi), %r10          /* x5 */
        mov     48(%rsi), %r11          /* x6 */
        mov     56(%rsi), %rbx          /* x7 */

        /* ---- sort lower half (0,1,2,3) ---- */
        CMPX    %rax, %rcx, %rbp        /* (0,1) */
        CMPX    %rdx, %r8,  %rbp        /* (2,3) */
        CMPX    %rax, %rdx, %rbp        /* (0,2) */
        CMPX    %rcx, %r8,  %rbp        /* (1,3) */
        CMPX    %rcx, %rdx, %rbp        /* (1,2) */

        /* ---- sort upper half (4,5,6,7) ---- */
        CMPX    %r9,  %r10, %rbp        /* (4,5) */
        CMPX    %r11, %rbx, %rbp        /* (6,7) */
        CMPX    %r9,  %r11, %rbp        /* (4,6) */
        CMPX    %r10, %rbx, %rbp        /* (5,7) */
        CMPX    %r10, %r11, %rbp        /* (5,6) */

        /* ---- odd-even merge of the two sorted halves ---- */
        CMPX    %rax, %r9,  %rbp        /* (0,4) */
        CMPX    %rdx, %r11, %rbp        /* (2,6) */
        CMPX    %rdx, %r9,  %rbp        /* (2,4) */
        CMPX    %rcx, %r10, %rbp        /* (1,5) */
        CMPX    %r8,  %rbx, %rbp        /* (3,7) */
        CMPX    %r8,  %r10, %rbp        /* (3,5) */
        CMPX    %rcx, %rdx, %rbp        /* (1,2) */
        CMPX    %r8,  %r9,  %rbp        /* (3,4) */
        CMPX    %r10, %r11, %rbp        /* (5,6) */

        /* store the sorted group */
        mov     %rax, 0(%rsi)
        mov     %rcx, 8(%rsi)
        mov     %rdx, 16(%rsi)
        mov     %r8,  24(%rsi)
        mov     %r9,  32(%rsi)
        mov     %r10, 40(%rsi)
        mov     %r11, 48(%rsi)
        mov     %rbx, 56(%rsi)

        add     $64, %rsi
        sub     $8, %rdi
        jg      .Lloop

.Ldone:
        pop     %rbp
        pop     %rbx
        ret

        .size   sort8, .-sort8
        .section        .note.GNU-stack,"",@progbits
