/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * y[i]   = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 * tmp[i] = sum_j A[i][j]*x[j]          (scratch, contents unchecked)
 *
 * System V AMD64 arguments:
 *   %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = B,
 *   %rcx = tmp, %r8 = x, %r9 = y
 *
 * Registers:
 *   %rax  = n & ~3                 (limit of the vectorized part)
 *   %r10  = row index i, %r11 = column index j
 *   %rsi, %rdx = base of the current rows of A and B
 *   %rcx, %r9  = &tmp[i], &y[i]
 *   %ymm2 = accumulator for A*x, %ymm3 = accumulator for B*x
 *   %ymm4, %ymm5, %xmm6 = temporaries
 * %xmm0 / %xmm1 are left untouched. Only AVX (256-bit) is used.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax                   /* %rax = n & ~3          */

        xorq    %r10, %r10                  /* i = 0                  */

        .p2align 4
.Lrow_loop:
        cmpq    %rdi, %r10
        jge     .Lrows_done

        /* clear the per-row accumulators */
        vpxor   %ymm2, %ymm2, %ymm2         /* sum of A[i][*] * x[*]  */
        vpxor   %ymm3, %ymm3, %ymm3         /* sum of B[i][*] * x[*]  */

        xorq    %r11, %r11                  /* j = 0                  */
        testq   %rax, %rax
        jz      .Lvector_done               /* n < 4: nothing to do   */

        .p2align 4
.Lvector_loop:
        vmovupd (%r8,%r11,8), %ymm4         /* x[j..j+3]              */
        vmovupd (%rsi,%r11,8), %ymm5        /* A[i][j..j+3]           */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm5        /* B[i][j..j+3]           */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvector_loop

.Lvector_done:
        /* reduce %ymm2 -> %xmm2[0]:  (a0+a2) + (a1+a3) */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vpermilpd $0x1, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        /* reduce %ymm3 -> %xmm3[0] */
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vpermilpd $0x1, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        /* scalar tail over columns %r11 .. n-1 (never reads past n) */
        cmpq    %rdi, %r11
        jge     .Lscalar_done

        .p2align 4
.Lscalar_loop:
        vmovsd  (%rsi,%r11,8), %xmm4        /* A[i][j] */
        vmovsd  (%rdx,%r11,8), %xmm5        /* B[i][j] */
        vmovsd  (%r8,%r11,8), %xmm6         /* x[j]    */
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = sum_A ; y[i] = alpha*sum_A + beta*sum_B */
        vmovsd  %xmm2, (%rcx)
        vmulsd  %xmm2, %xmm0, %xmm4         /* alpha * sum_A */
        vmulsd  %xmm3, %xmm1, %xmm5         /* beta  * sum_B */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)

        /* next row */
        addq    $8, %rcx
        addq    $8, %r9
        leaq    (%rsi,%rdi,8), %rsi         /* A += n */
        leaq    (%rdx,%rdi,8), %rdx         /* B += n */
        addq    $1, %r10
        jmp     .Lrow_loop

.Lrows_done:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
