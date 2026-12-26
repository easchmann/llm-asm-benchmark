/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * Computes   x1 = x1 + A * y_1    and    x2 = x2 + A^T * y_2
 * with A an n x n matrix in row-major order (A[i*n + j]).
 * x1, x2 receive *additive* updates; arrays do not overlap; n >= 1.
 *
 * System V AMD64 registers:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : columns done by SIMD */
        xorl    %r10d, %r10d            /* row counter                        */

        .p2align 4
.Lrow:
        vxorps  %ymm2, %ymm2, %ymm2     /* ymm2 = partial dot product of row   */
        vbroadcastsd (%r8), %ymm3       /* ymm3 = y_2[i] in all lanes          */
        xorl    %r11d, %r11d            /* column index j                      */

        testq   %rax, %rax              /* n < 4 ? -> scalar path only         */
        je      .Lscalar

        .p2align 4
.Lvec:
        vmovupd (%r9,%r11,8), %ymm4          /* A[i][j..j+3]                  */
        vmulpd  (%rcx,%r11,8), %ymm4, %ymm5  /*   * y_1[j..j+3]               */
        vaddpd  %ymm5, %ymm2, %ymm2          /* accumulate x1 dot product     */
        vmulpd  %ymm3, %ymm4, %ymm5          /*   * y_2[i]                    */
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm5  /*   + x2[j..j+3]                */
        vmovupd %ymm5, (%rdx,%r11,8)         /* x2[j..j+3] += A[i][j..] * y_2 */
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

        /* reduce the four lanes of ymm2 into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lrowend
.Lscal:
        vmovsd  (%r9,%r11,8), %xmm4
        vmulsd  (%rcx,%r11,8), %xmm4, %xmm5  /* A[i][j] * y_1[j]              */
        vaddsd  %xmm5, %xmm2, %xmm2          /* sum += ...                    */
        vmulsd  %xmm3, %xmm4, %xmm5          /* A[i][j] * y_2[i]              */
        vaddsd  (%rdx,%r11,8), %xmm5, %xmm5  /* x2[j] + ...                   */
        vmovsd  %xmm5, (%rdx,%r11,8)
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lscal

.Lrowend:
        vaddsd  (%rsi), %xmm2, %xmm2         /* x1[i] = x1[i] + sum           */
        vmovsd  %xmm2, (%rsi)

        addq    $8, %rsi                     /* next element of x1            */
        addq    $8, %r8                      /* next element of y_2           */
        leaq    (%r9,%rdi,8), %r9            /* next row of A (+ 8*n bytes)   */
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
