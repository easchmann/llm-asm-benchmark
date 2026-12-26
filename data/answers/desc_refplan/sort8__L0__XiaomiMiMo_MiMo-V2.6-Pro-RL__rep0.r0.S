    .text
    .globl  sort8
    .type   sort8, @function

/* compare-exchange (p, q): if *p > *q (signed), swap them.
 * rbp is used as the temporary; cmov does not change flags, so one cmp
 * serves both conditional moves. */
.macro  cmx     p, q
        movq    \p, %rbp        /* rbp = old p            */
        cmpq    \q, \p          /* flags from (p - q)     */
        cmovgq  \q, \p          /* if p > q: p = q        */
        cmovgq  %rbp, \q        /* if p > q: q = old p    */
.endm

sort8:
        pushq   %rbx            /* callee-saved, holds element 7 */
        pushq   %rbp            /* callee-saved, holds the temp   */

        shrq    $3, %rdi        /* rdi = number of 8-element groups */
.Lgroup:
        /* load one group of 8 longs */
        movq    0(%rsi),  %rax  /* v0 */
        movq    8(%rsi),  %rcx  /* v1 */
        movq    16(%rsi), %rdx  /* v2 */
        movq    24(%rsi), %r8   /* v3 */
        movq    32(%rsi), %r9   /* v4 */
        movq    40(%rsi), %r10  /* v5 */
        movq    48(%rsi), %r11  /* v6 */
        movq    56(%rsi), %rbx  /* v7 */

        /* the 19 compare-exchange steps, in the given order */
        cmx     %rax, %rcx      /* (0,1) */
        cmx     %rdx, %r8       /* (2,3) */
        cmx     %r9,  %r10      /* (4,5) */
        cmx     %r11, %rbx      /* (6,7) */
        cmx     %rax, %rdx      /* (0,2) */
        cmx     %rcx, %r8       /* (1,3) */
        cmx     %r9,  %r11      /* (4,6) */
        cmx     %r10, %rbx      /* (5,7) */
        cmx     %rcx, %rdx      /* (1,2) */
        cmx     %r10, %r11      /* (5,6) */
        cmx     %rax, %r9       /* (0,4) */
        cmx     %r8,  %rbx      /* (3,7) */
        cmx     %rcx, %r10      /* (1,5) */
        cmx     %rdx, %r11      /* (2,6) */
        cmx     %rcx, %r9       /* (1,4) */
        cmx     %r8,  %r11      /* (3,6) */
        cmx     %rdx, %r9       /* (2,4) */
        cmx     %r8,  %r10      /* (3,5) */
        cmx     %r8,  %r9       /* (3,4) */

        /* store the sorted group back */
        movq    %rax, 0(%rsi)   /* v0 */
        movq    %rcx, 8(%rsi)   /* v1 */
        movq    %rdx, 16(%rsi)  /* v2 */
        movq    %r8,  24(%rsi)  /* v3 */
        movq    %r9,  32(%rsi)  /* v4 */
        movq    %r10, 40(%rsi)  /* v5 */
        movq    %r11, 48(%rsi)  /* v6 */
        movq    %rbx, 56(%rsi)  /* v7 */

        addq    $64, %rsi       /* next group */
        decq    %rdi
        jnz     .Lgroup

        popq    %rbp
        popq    %rbx
        ret
        .size   sort8, .-sort8

        .section        .note.GNU-stack,"",@progbits
