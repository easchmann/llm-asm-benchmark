/* gesummv.S
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Computes y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 * (tmp[i] receives the intermediate sum for A).  Row-major n x n matrices.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi
        jle     .Ldone                     /* n >= 1 in practice */

        movq    %rdi, %rax
        andq    $-4, %rax                  /* rax = floor(n/4)*4 = SIMD bound */

        xorq    %r10, %r10                 /* row index i */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2        /* accumulator for A */
        vxorpd  %ymm3, %ymm3, %ymm3        /* accumulator for B */
        xorq    %r11, %r11                 /* column index j */

        testq   %rax, %rax
        jle     .Lvec_done

        .p2align 4
.Lvec:
        vmovupd (%r8,%r11,8), %ymm4        /* x[j..j+3] */
        vmovupd (%rsi,%r11,8), %ymm5       /* A[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm5       /* B[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

.Lvec_done:
        /* horizontal sum of A accumulator -> xmm6 */
        vextractf128 $1, %ymm2, %xmm8
        vaddpd  %xmm8, %xmm2, %xmm8        /* [a0+a2, a1+a3] */
        vunpckhpd %xmm8, %xmm8, %xmm6      /* [a1+a3, a1+a3] */
        vaddsd  %xmm8, %xmm6, %xmm6        /* total */

        /* horizontal sum of B accumulator -> xmm7 */
        vextractf128 $1, %ymm3, %xmm9
        vaddpd  %xmm9, %xmm3, %xmm9
        vunpckhpd %xmm9, %xmm9, %xmm7
        vaddsd  %xmm9, %xmm7, %xmm7

        /* scalar tail for columns rax..n-1 */
        cmpq    %rdi, %r11
        jge     .Lsca_done

        .p2align 4
.Lsca:
        vmovsd  (%r8,%r11,8), %xmm11       /* x[j] */
        vmovsd  (%rsi,%r11,8), %xmm8       /* A[i][j] */
        vmulsd  %xmm11, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm6, %xmm6
        vmovsd  (%rdx,%r11,8), %xmm8       /* B[i][j] */
        vmulsd  %xmm11, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lsca

.Lsca_done:
        /* tmp[i] = Ax ; y[i] = alpha*Ax + beta*Bx */
        vmovsd  %xmm6, (%rcx,%r10,8)
        vmulsd  %xmm0, %xmm6, %xmm8        /* alpha * Ax */
        vmulsd  %xmm1, %xmm7, %xmm9        /* beta  * Bx */
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  %xmm8, (%r9,%r10,8)

        addq    $1, %r10
        leaq    (%rsi,%rdi,8), %rsi        /* next row of A */
        leaq    (%rdx,%rdi,8), %rdx        /* next row of B */
        cmpq    %rdi, %r10
        jl      .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
