/*
 * sort8 - in-place sorting network for groups of 8 64-bit signed integers.
 *
 * void sort8(long n, long *a);
 *
 * System V AMD64: n in %rdi, a in %rsi. n is a positive multiple of 8.
 * The 8 elements of each group live in GPRs and are sorted with the 19
 * compare-exchange steps of the given network, each step implemented
 * branch-free with a comparison and two conditional moves.
 */

        .text

        .globl  sort8
        .type   sort8, @function
sort8:
        pushq   %rbx                    /* callee-saved */
        pushq   %rbp                    /* callee-saved, used as swap temp */

        shrq    $3, %rdi                /* number of 8-element groups */

.Lgroup:
        /* load v[0..7] into rax,rcx,rdx,r8,r9,r10,r11,rbx */
        movq     0(%rsi), %rax          /* v[0] */
        movq     8(%rsi), %rcx          /* v[1] */
        movq    16(%rsi), %rdx          /* v[2] */
        movq    24(%rsi), %r8           /* v[3] */
        movq    32(%rsi), %r9           /* v[4] */
        movq    40(%rsi), %r10          /* v[5] */
        movq    48(%rsi), %r11          /* v[6] */
        movq    56(%rsi), %rbx          /* v[7] */

        /* compare-exchange network (0,1) (2,3) (4,5) (6,7)
                                      (0,2) (1,3) (4,6) (5,7)
                                      (1,2) (5,6)
                                      (0,4) (3,7) (1,5) (2,6)
                                      (1,4) (3,6) (2,4) (3,5)
                                      (3,4)                              */

        cmx     %rax, %rcx              /* (0,1) */
        cmx     %rdx, %r8               /* (2,3) */
        cmx     %r9, %r10               /* (4,5) */
        cmx     %r11, %rbx              /* (6,7) */
        cmx     %rax, %rdx              /* (0,2) */
        cmx     %rcx, %r8               /* (1,3) */
        cmx     %r9, %r11               /* (4,6) */
        cmx     %r10, %rbx              /* (5,7) */
        cmx     %rcx, %rdx              /* (1,2) */
        cmx     %r10, %r11              /* (5,6) */
        cmx     %rax, %r9               /* (0,4) */
        cmx     %r8, %rbx               /* (3,7) */
        cmx     %rcx, %r10              /* (1,5) */
        cmx     %rdx, %r11              /* (2,6) */
        cmx     %rcx, %r9               /* (1,4) */
        cmx     %r8, %r11               /* (3,6) */
        cmx     %rdx, %r9               /* (2,4) */
        cmx     %r8, %r10               /* (3,5) */
        cmx     %r8, %r9                /* (3,4) */

        /* store v[0..7] back */
        movq    %rax,     0(%rsi)
        movq    %rcx,     8(%rsi)
        movq    %rdx,    16(%rsi)
        movq    %r8,     24(%rsi)
        movq    %r9,     32(%rsi)
        movq    %r10,    40(%rsi)
        movq    %r11,    48(%rsi)
        movq    %rbx,    56(%rsi)

        addq    $64, %rsi               /* next group */
        decq    %rdi
        jnz     .Lgroup

        popq    %rbp
        popq    %rbx
        ret

        .size   sort8, .-sort8

/* ------------------------------------------------------------------ *
 * cmx p, q : branch-free compare-exchange of two GPRs (signed order).
 *   tmp = p;  if (p > q) { p = q; q = tmp; }
 * The flags set by cmp survive both conditional moves, so one compare
 * serves both moves.  p and q must be distinct and must not be %rbp.
 * ------------------------------------------------------------------ */
        .macro  cmx     p, q
        movq    \p, %rbp                /* tmp = p                     */
        cmpq    \q, \p                  /* flags for (p - q), signed   */
        cmovg   \q, \p                  /* p = q   if p > q            */
        cmovg   %rbp, \q                /* q = tmp if p > q            */
        .endm

        .section .note.GNU-stack,"",@progbits
