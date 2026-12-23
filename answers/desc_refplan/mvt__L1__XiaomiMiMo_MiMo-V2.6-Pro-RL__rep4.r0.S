/*
 * mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]     (row product)
 *   x2[i] += sum_j A[j][i] * y_2[j]     (column product)
 *
 * A is n x n, row-major.  Both products are computed in a single pass over A:
 * while scanning row i we accumulate its dot product with y_1 and we add
 * A[i][j]*y_2[i] into x2[j] for every column j.
 *
 * All work is done with caller-saved registers only; no stack frame, no calls.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        /* rdi = n
         * rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row pointer)
         * r10 = i (row index), r11 = j (column index), rax = n & -4 (vector limit)
         */
        movq    %rdi, %rax
        andq    $-4, %rax               /* highest multiple of 4 <= n */
        xorq    %r10, %r10              /* i = 0 */

        .p2align 4
.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot product accumulator (4 lanes) */
        vbroadcastsd (%r8, %r10, 8), %ymm3      /* y_2[i] replicated 4x */
        xorq    %r11, %r11              /* j = 0 */

        cmpq    %rax, %r11
        jge     .Lvector_done

        .p2align 4
.Lvector:
        vmovupd (%r9, %r11, 8), %ymm4           /* A[i][j..j+3] */
        vmulpd  (%rcx, %r11, 8), %ymm4, %ymm5   /* A * y_1[j..j+3] */
        vaddpd  %ymm5, %ymm2, %ymm2             /* accumulate dot product  */
        vmulpd  %ymm3, %ymm4, %ymm4             /* A * y_2[i] */
        vaddpd  (%rdx, %r11, 8), %ymm4, %ymm4   /* x2[j..j+3] += ... */
        vmovupd %ymm4, (%rdx, %r11, 8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvector

.Lvector_done:
        /* horizontal reduction of ymm2 into the low lane of xmm2 */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2              /* [a0+a2, a1+a3, -, -] */
        vpermilpd $1, %xmm2, %xmm5               /* swap the two doubles */
        vaddsd  %xmm5, %xmm2, %xmm2              /* full sum in lane 0 */

        /* scalar tail: j from current value up to n */
.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lscalar_done
        vmovsd  (%r9, %r11, 8), %xmm4            /* A[i][j] */
        vmulsd  (%rcx, %r11, 8), %xmm4, %xmm5    /* A * y_1[j] */
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm4, %xmm4              /* A * y_2[i] */
        vaddsd  (%rdx, %r11, 8), %xmm4, %xmm4    /* x2[j] += ... */
        vmovsd  %xmm4, (%rdx, %r11, 8)
        addq    $1, %r11
        jmp     .Lscalar

.Lscalar_done:
        vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2    /* x1[i] += dot */
        vmovsd  %xmm2, (%rsi, %r10, 8)

        leaq    (%r9, %rdi, 8), %r9              /* advance row pointer by 8*n */
        addq    $1, %r10
        cmpq    %rdi, %r10
        jl      .Lrow_loop

        vzeroupper
        ret
        .size   mvt, .-mvt
