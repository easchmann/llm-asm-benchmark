/* ----------------------------------------------------------------------
   void sort8(long n, long *a);

   Sorts each consecutive block of 8 64-bit signed integers in-place
   using a 19-comparison bitonic sorting network.

   Network stages (pairs compared):
     Stage 1: (0,1)(2,3)(4,5)(6,7) ascending
     Stage 2: (0,2)(1,3)(4,6)(5,7)  first half asc, second half desc
     Stage 3: (0,1)(2,3)(4,5)(6,7)  first half asc, second half desc
     Stage 4: (0,4)(1,5)(2,6)(3,7) ascending
     Stage 5: (0,2)(1,3)(4,6)(5,7) ascending
     Stage 6: (0,1)(2,3)(4,5)(6,7) ascending

   Each comparison-exchange is done in registers with cmov.
------------------------------------------------------------------------ */

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        /* rdi = n (number of elements), rsi = a (base pointer) */
        /* Compute end = a + 8*n bytes */
        leaq    (%rsi,%rdi,8), %rax     /* rax = end pointer (byte) */

        /* If n == 0 just return */
        cmpq    %rsi, %rax
        jbe     .Ldone

        movq    %rax, %r8               /* r8 = end */
        movq    %rsi, %r9               /* r9 = current block ptr */
.Lblock:
        /* ---------- Stage 1: (0,1)(2,3)(4,5)(6,7) ascending ---------- */
        /* (0,1) */
        movq    0(%r9), %rax
        movq    8(%r9), %rcx
        cmpq    %rcx, %rax
        cmovgq  %rcx, %rdx              /* rdx = min */
        cmovgq  %rax, %rsi              /* rsi = max */
        cmovleq %rax, %rdx
        cmovleq %rcx, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 8(%r9)
        /* (2,3) */
        movq    16(%r9), %rax
        movq    24(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 16(%r9)
        movq    %rsi, 24(%r9)
        /* (4,5) */
        movq    32(%r9), %rax
        movq    40(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 32(%r9)
        movq    %rsi, 40(%r9)
        /* (6,7) */
        movq    48(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 48(%r9)
        movq    %rsi, 56(%r9)

        /* ---------- Stage 2: (0,2)(1,3) asc, (4,6)(5,7) desc ---------- */
        /* (0,2) asc */
        movq    0(%r9), %rax
        movq    16(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 16(%r9)
        /* (1,3) asc */
        movq    8(%r9), %rax
        movq    24(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 8(%r9)
        movq    %rsi, 24(%r9)
        /* (4,6) desc: max at 4, min at 6 */
        movq    32(%r9), %rax
        movq    48(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rcx, %rdx              /* rdx = max candidate */
        movq    %rax, %rsi              /* rsi = min candidate */
        cmovgeq %rax, %rdx
        cmovgeq %rcx, %rsi
        movq    %rdx, 32(%r9)
        movq    %rsi, 48(%r9)
        /* (5,7) desc: max at 5, min at 7 */
        movq    40(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rsi
        cmovgeq %rax, %rdx
        cmovgeq %rcx, %rsi
        movq    %rdx, 40(%r9)
        movq    %rsi, 56(%r9)

        /* ---------- Stage 3: (0,1)(2,3) asc, (4,5)(6,7) desc ---------- */
        movq    0(%r9), %rax
        movq    8(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 8(%r9)

        movq    16(%r9), %rax
        movq    24(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 16(%r9)
        movq    %rsi, 24(%r9)

        movq    32(%r9), %rax
        movq    40(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rsi
        cmovgeq %rax, %rdx
        cmovgeq %rcx, %rsi
        movq    %rdx, 32(%r9)
        movq    %rsi, 40(%r9)

        movq    48(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rsi
        cmovgeq %rax, %rdx
        cmovgeq %rcx, %rsi
        movq    %rdx, 48(%r9)
        movq    %rsi, 56(%r9)

        /* ---------- Stage 4: (0,4)(1,5)(2,6)(3,7) ascending ---------- */
        movq    0(%r9), %rax
        movq    32(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 32(%r9)

        movq    8(%r9), %rax
        movq    40(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 8(%r9)
        movq    %rsi, 40(%r9)

        movq    16(%r9), %rax
        movq    48(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 16(%r9)
        movq    %rsi, 48(%r9)

        movq    24(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 24(%r9)
        movq    %rsi, 56(%r9)

        /* ---------- Stage 5: (0,2)(1,3)(4,6)(5,7) all ascending ---------- */
        movq    0(%r9), %rax
        movq    16(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 16(%r9)

        movq    8(%r9), %rax
        movq    24(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 8(%r9)
        movq    %rsi, 24(%r9)

        movq    32(%r9), %rax
        movq    48(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 32(%r9)
        movq    %rsi, 48(%r9)

        movq    40(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 40(%r9)
        movq    %rsi, 56(%r9)

        /* ---------- Stage 6: (0,1)(2,3)(4,5)(6,7) all ascending ---------- */
        movq    0(%r9), %rax
        movq    8(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 0(%r9)
        movq    %rsi, 8(%r9)

        movq    16(%r9), %rax
        movq    24(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 16(%r9)
        movq    %rsi, 24(%r9)

        movq    32(%r9), %rax
        movq    40(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 32(%r9)
        movq    %rsi, 40(%r9)

        movq    48(%r9), %rax
        movq    56(%r9), %rcx
        cmpq    %rcx, %rax
        movq    %rax, %rdx
        movq    %rcx, %rsi
        cmovgq  %rcx, %rdx
        cmovgq  %rax, %rsi
        movq    %rdx, 48(%r9)
        movq    %rsi, 56(%r9)

        /* Advance to next block */
        leaq    64(%r9), %r9
        cmpq    %r8, %r9
        jb      .Lblock

.Ldone:
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
