/* cholesky: right-looking Cholesky (lower triangular, in-place, row-major)
 *
 *   long cholesky(long n, double *A);
 *     rdi = n, rsi = A
 *     returns 0 on success, or j+1 if the j-th pivot is not > 0
 *
 * Arithmetic is performed in the exact same order as the reference C code
 * (strictly sequential subsd on the accumulator), so results are
 * bit-identical to the scalar reference.  The inner reductions are
 * unrolled 4x to hide load/address latency without reassociating.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        testq   %rdi, %rdi
        jle     .Lok                    /* n <= 0: nothing to do */

        movq    %rdi, %r8               /* r8  = n                        */
        leaq    0(,%r8,8), %r10         /* r10 = row stride in bytes      */
        xorl    %r11d, %r11d            /* r11 = j = 0                    */
        movq    %rsi, %r12              /* r12 = &A[j*n]                  */

/* ---------------------------------------------------------------- */
/* for (j = 0; j < n; j++)                                          */
/* ---------------------------------------------------------------- */
.Lj_loop:
        movsd   (%r12,%r11,8), %xmm0    /* d = A[j*n+j]                   */

        /* d -= A[j*n+k] * A[j*n+k]  for k = 0 .. j-1 */
        xorl    %ecx, %ecx              /* k = 0                          */
        movq    %r11, %rdx
        andq    $-4, %rdx               /* rdx = j & ~3                   */
        jmp     .Ldiag_test4

        .p2align 4
.Ldiag_body4:
        movsd     (%r12,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        movsd   8 (%r12,%rcx,8), %xmm2
        mulsd   %xmm2, %xmm2
        subsd   %xmm2, %xmm0
        movsd   16(%r12,%rcx,8), %xmm3
        mulsd   %xmm3, %xmm3
        subsd   %xmm3, %xmm0
        movsd   24(%r12,%rcx,8), %xmm4
        mulsd   %xmm4, %xmm4
        subsd   %xmm4, %xmm0
        addq    $4, %rcx
.Ldiag_test4:
        cmpq    %rdx, %rcx
        jb      .Ldiag_body4
        jmp     .Ldiag_test1

.Ldiag_body1:
        movsd   (%r12,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
.Ldiag_test1:
        cmpq    %r11, %rcx
        jb      .Ldiag_body1

        /* if (!(d > 0.0)) return j + 1; */
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm0             /* CF|ZF set iff !(d > 0) or NaN */
        jbe     .Lfail

        sqrtsd  %xmm0, %xmm0             /* d = sqrt(d)                   */
        movsd   %xmm0, (%r12,%r11,8)     /* A[j*n+j] = d                  */

        /* for (i = j+1; i < n; i++) */
        leaq    1(%r11), %r13            /* r13 = i                       */
        cmpq    %r8, %r13
        jae     .Lj_next
        leaq    (%r12,%r10), %r14        /* r14 = &A[i*n]                 */

        .p2align 4
.Li_loop:
        movsd   (%r14,%r11,8), %xmm1     /* s = A[i*n+j]                  */

        /* s -= A[i*n+k] * A[j*n+k]  for k = 0 .. j-1 */
        xorl    %ecx, %ecx
        movq    %r11, %rdx
        andq    $-4, %rdx
        jmp     .Lin_test4

        .p2align 4
.Lin_body4:
        movsd     (%r14,%rcx,8), %xmm2
        mulsd     (%r12,%rcx,8), %xmm2
        subsd   %xmm2, %xmm1
        movsd   8 (%r14,%rcx,8), %xmm3
        mulsd   8 (%r12,%rcx,8), %xmm3
        subsd   %xmm3, %xmm1
        movsd   16(%r14,%rcx,8), %xmm4
        mulsd   16(%r12,%rcx,8), %xmm4
        subsd   %xmm4, %xmm1
        movsd   24(%r14,%rcx,8), %xmm5
        mulsd   24(%r12,%rcx,8), %xmm5
        subsd   %xmm5, %xmm1
        addq    $4, %rcx
.Lin_test4:
        cmpq    %rdx, %rcx
        jb      .Lin_body4
        jmp     .Lin_test1

.Lin_body1:
        movsd   (%r14,%rcx,8), %xmm2
        mulsd   (%r12,%rcx,8), %xmm2
        subsd   %xmm2, %xmm1
        incq    %rcx
.Lin_test1:
        cmpq    %r11, %rcx
        jb      .Lin_body1

        divsd   %xmm0, %xmm1             /* s / d                         */
        movsd   %xmm1, (%r14,%r11,8)     /* A[i*n+j] = s/d                */

        addq    %r10, %r14               /* next row                      */
        incq    %r13
        cmpq    %r8, %r13
        jb      .Li_loop

.Lj_next:
        addq    %r10, %r12               /* &A[(j+1)*n]                   */
        incq    %r11
        cmpq    %r8, %r11
        jb      .Lj_loop

.Lok:
        xorl    %eax, %eax
        jmp     .Ldone

.Lfail:
        leaq    1(%r11), %rax            /* return j + 1                  */

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
