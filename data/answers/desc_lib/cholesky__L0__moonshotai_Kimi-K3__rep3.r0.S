/* cholesky.S -- long cholesky(long n, double *A)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = A (row-major n x n matrix, in/out)
 *   returns long in %rax
 *
 * Lower-triangular Cholesky factorization.  Returns 0 on success,
 * or j+1 if column j has a non-positive pivot.
 *
 * Uses only SSE2 instructions and calls no other function.  The
 * floating-point operations are performed in exactly the same order
 * as the scalar C code, so results are bit-identical to the reference.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        xorl    %ebx, %ebx              /* j = 0 */

.Louter:
        cmpq    %rdi, %rbx
        jge     .Lret0                  /* if (j >= n) return 0 */

        /* r12 = &A[j*n] */
        movq    %rbx, %rax
        imulq   %rdi, %rax              /* rax = j*n */
        leaq    (%rsi,%rax,8), %r12

        /* d = A[j*n + j] */
        movsd   (%r12,%rbx,8), %xmm0

        /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k]; */
        xorl    %ecx, %ecx              /* k = 0 */
.Lkdiag:
        cmpq    %rbx, %rcx
        jge     .Lkdiag_done
        movsd   (%r12,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Lkdiag
.Lkdiag_done:

        /* if (!(d > 0.0)) return j + 1;
         * compare d against 0.0: `jbe` is taken for d <= 0 and for NaN,
         * which is exactly "not (d > 0.0)". */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lfail

        sqrtsd  %xmm0, %xmm0            /* d = sqrt(d) */
        movsd   %xmm0, (%r12,%rbx,8)    /* A[j*n+j] = d */

        leaq    1(%rbx), %r13           /* i = j + 1 */
.Li_loop:
        cmpq    %rdi, %r13
        jge     .Li_done                /* if (i >= n) next column */

        /* r14 = &A[i*n] */
        movq    %r13, %rax
        imulq   %rdi, %rax              /* rax = i*n */
        leaq    (%rsi,%rax,8), %r14

        /* s = A[i*n + j] */
        movsd   (%r14,%rbx,8), %xmm2

        /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k]; */
        xorl    %ecx, %ecx              /* k = 0 */
.Lkinner:
        cmpq    %rbx, %rcx
        jge     .Lkinner_done
        movsd   (%r14,%rcx,8), %xmm3    /* A[i*n+k] */
        mulsd   (%r12,%rcx,8), %xmm3    /* * A[j*n+k] */
        subsd   %xmm3, %xmm2
        incq    %rcx
        jmp     .Lkinner
.Lkinner_done:

        divsd   %xmm0, %xmm2            /* s / d */
        movsd   %xmm2, (%r14,%rbx,8)    /* A[i*n+j] = s / d */

        incq    %r13
        jmp     .Li_loop
.Li_done:
        incq    %rbx
        jmp     .Louter

.Lfail:
        leaq    1(%rbx), %rax           /* return j + 1 */
        jmp     .Lepilogue
.Lret0:
        xorl    %eax, %eax              /* return 0 */
.Lepilogue:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
