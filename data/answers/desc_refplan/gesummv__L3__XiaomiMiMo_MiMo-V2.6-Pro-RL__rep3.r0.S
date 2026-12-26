/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 * tmp[i] holds the unscaled A*x element.
 *
 * System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B,
 *                 rcx=tmp, r8=x, r9=y
 *
 * Registers used:
 *   rax          = n & -4        (limit of the vectorized part)
 *   r10          = row index i
 *   r11          = column index j
 *   rsi, rdx     = pointers to the current rows of A and B
 *   rcx, r9      = pointers to tmp[i] and y[i]
 *   ymm2         = accumulator for A*x,  ymm3 = accumulator for B*x
 *   ymm4, ymm5, xmm6 = temporaries
 * xmm0 / xmm1 are preserved, no caller-saved state is needed.
 *
 * Only AVX (256-bit) instructions are used, no call is made.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        mov     rax, rdi
        and     rax, -4                 /* rax = n & ~3 */

        xor     r10, r10                /* i = 0 */

        .p2align 4
.Lrow_loop:
        cmp     r10, rdi
        jge     .Lrows_done

        /* clear the two row accumulators */
        vpxor   ymm2, ymm2, ymm2        /* sum of A[i][*] * x[*] */
        vpxor   ymm3, ymm3, ymm3        /* sum of B[i][*] * x[*] */

        xor     r11, r11                /* j = 0 */
        test    rax, rax
        jz      .Lvector_done

        .p2align 4
.Lvector_loop:
        vmovupd ymm4, [r8  + r11*8]     /* x[j..j+3]                */
        vmovupd ymm5, [rsi + r11*8]     /* A[i][j..j+3]             */
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm2, ymm2, ymm5
        vmovupd ymm5, [rdx + r11*8]     /* B[i][j..j+3]             */
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm3, ymm3, ymm5
        add     r11, 4
        cmp     r11, rax
        jl      .Lvector_loop

.Lvector_done:
        /* horizontal reduction of ymm2 -> xmm2[0] */
        vextractf128 xmm5, ymm2, 1
        vaddpd  xmm2, xmm2, xmm5        /* [a0+a2, a1+a3]           */
        vpermilpd xmm5, xmm2, 1         /* [a1+a3, a0+a2]           */
        vaddsd  xmm2, xmm2, xmm5        /* full sum in xmm2[0]      */

        /* horizontal reduction of ymm3 -> xmm3[0] */
        vextractf128 xmm5, ymm3, 1
        vaddpd  xmm3, xmm3, xmm5
        vpermilpd xmm5, xmm3, 1
        vaddsd  xmm3, xmm3, xmm5

        /* scalar tail: handles the remainder columns (j = rax .. n-1) */
        cmp     r11, rdi
        jge     .Lscalar_done

        .p2align 4
.Lscalar_loop:
        vmovsd  xmm4, [rsi + r11*8]     /* A[i][j] */
        vmovsd  xmm5, [rdx + r11*8]     /* B[i][j] */
        vmovsd  xmm6, [r8  + r11*8]     /* x[j]    */
        vmulsd  xmm4, xmm4, xmm6
        vaddsd  xmm2, xmm2, xmm4
        vmulsd  xmm5, xmm5, xmm6
        vaddsd  xmm3, xmm3, xmm5
        add     r11, 1
        cmp     r11, rdi
        jl      .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = sum_A ; y[i] = alpha*sum_A + beta*sum_B */
        vmovsd  [rcx], xmm2
        vmulsd  xmm4, xmm0, xmm2        /* alpha * sum_A */
        vmulsd  xmm5, xmm1, xmm3        /* beta  * sum_B */
        vaddsd  xmm4, xmm4, xmm5
        vmovsd  [r9], xmm4

        /* advance to the next row */
        add     rcx, 8
        add     r9, 8
        lea     rsi, [rsi + rdi*8]      /* A += n */
        lea     rdx, [rdx + rdi*8]      /* B += n */
        add     r10, 1
        jmp     .Lrow_loop

.Lrows_done:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
