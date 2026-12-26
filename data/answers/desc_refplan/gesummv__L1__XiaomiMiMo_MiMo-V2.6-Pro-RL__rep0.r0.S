/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64:  n -> rdi, A -> rsi, B -> rdx, tmp -> rcx,
 *                  x -> r8, y -> r9, alpha -> xmm0, beta -> xmm1
 *
 * A and B are n x n row-major matrices; tmp, x, y are length-n vectors.
 * For each row i:
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : end of vector part */
        xorq    %r10, %r10              /* r10 = i = 0 */

        .p2align 4
.Lrow:
        cmpq    %rdi, %r10
        jge     .Lend                   /* i == n : done */

        vpxor   %ymm2, %ymm2, %ymm2     /* sum over row of A */
        vpxor   %ymm3, %ymm3, %ymm3     /* sum over row of B */

        xorq    %r11, %r11              /* j = 0 */
        testq   %rax, %rax
        jz      .Lvecdone               /* n < 4 : no vector part */

        .p2align 4
.Lvec:
        vmovupd (%r8,%r11,8), %ymm4     /* x[j..j+3] */
        vmovupd (%rsi,%r11,8), %ymm5    /* A[i][j..j+3] */
        vmovupd (%rdx,%r11,8), %ymm6    /* B[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

.Lvecdone:
        /* reduce the 4 lane sums of ymm2 into the low lane of xmm2 */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm2, %xmm4, %xmm4     /* [a0+a2, a1+a3] */
        vmovhlps %xmm4, %xmm4, %xmm5    /* [a1+a3] */
        vaddsd  %xmm5, %xmm4, %xmm2     /* a0+a1+a2+a3 */

        /* same for ymm3 into xmm3 */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vmovhlps %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm3

        cmpq    %rdi, %r11
        jge     .Lrowdone               /* n was a multiple of 4 */

        .p2align 4
.Lscalar:
        vmovsd  (%rsi,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     /* accumulate A[i][j]*x[j] */
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  (%r8,%r11,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     /* accumulate B[i][j]*x[j] */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lscalar

.Lrowdone:
        vmovsd  %xmm2, (%rcx,%r10,8)    /* tmp[i] = sum over A row */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i] */
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta * (sum over B row) */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)     /* y[i] = ... */

        incq    %r10                    /* i++ */
        leaq    (%rsi,%rdi,8), %rsi     /* advance to next row of A */
        leaq    (%rdx,%rdi,8), %rdx     /* advance to next row of B */
        jmp     .Lrow

.Lend:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
