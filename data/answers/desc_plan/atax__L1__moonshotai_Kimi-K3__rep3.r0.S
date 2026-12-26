/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register use (all caller-saved, no stack frame):
 *   rax = n4 = n & -4          (bound for all 256-bit vector loops)
 *   r10 = i                    (row index)
 *   r11 = j                    (column index; flows from vector loop
 *                               straight into its scalar remainder)
 *   rdx = pointer to current row of A (advanced by 8*n bytes per row)
 *   ymm0/xmm0 = dot-product partial sums / scalar tmp[i]
 *   ymm1/xmm1 = broadcast tmp[i] / dot scratch
 *   ymm2/xmm2, ymm3/xmm3 = y-update scratch
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    /* n4 = n & -4 (element count; 0 if n < 4) */
    movq    %rsi, %rax
    andq    $-4, %rax

    /* zero vector used for clearing y */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* ---- Phase A: y[0..n-1] = 0 (stores only) ---- */
    xorq    %r11, %r11              /* j = 0 */
    cmpq    %rax, %r11
    jge     .Lzero_rem_test
.Lzero_vec:
    vmovupd %ymm0, (%r8, %r11, 8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lzero_vec
.Lzero_rem_test:
    cmpq    %rsi, %r11
    jge     .Lzero_done
.Lzero_rem:
    vmovsd  %xmm0, (%r8, %r11, 8)
    addq    $1, %r11
    cmpq    %rsi, %r11
    jl      .Lzero_rem
.Lzero_done:

    /* ---- Phase B: outer loop over rows i = 0..m-1 ---- */
    xorq    %r10, %r10              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Lret                   /* m >= 1 by contract; guard anyway */
.Lrow:
    /* --- dot product: tmp[i] = sum_j A[i][j] * x[j] --- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4 independent partial sums */
    xorq    %r11, %r11              /* j = 0 */
    cmpq    %rax, %r11
    jge     .Ldot_reduce
.Ldot_vec:
    vmovupd (%rdx, %r11, 8), %ymm1
    vmulpd  (%rcx, %r11, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Ldot_vec
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1   /* fold 256 -> 128 */
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   /* fold 128 -> 64 */
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rsi, %r11              /* scalar remainder, j continues */
    jge     .Ldot_done
.Ldot_rem:
    vmovsd  (%rdx, %r11, 8), %xmm1
    vmulsd  (%rcx, %r11, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %rsi, %r11
    jl      .Ldot_rem
.Ldot_done:
    vmovsd  %xmm0, (%r9, %r10, 8)   /* tmp[i] = dot */

    /* --- rank-1 update: y[j] += A[i][j] * tmp[i] --- */
    vbroadcastsd (%r9, %r10, 8), %ymm1
    xorq    %r11, %r11              /* j = 0 */
    cmpq    %rax, %r11
    jge     .Lupd_rem_test
.Lupd_vec:
    vmovupd (%r8, %r11, 8), %ymm2
    vmulpd  (%rdx, %r11, 8), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %r11, 8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lupd_vec
.Lupd_rem_test:
    cmpq    %rsi, %r11
    jge     .Lupd_done
.Lupd_rem:
    vmovsd  (%r8, %r11, 8), %xmm2
    vmulsd  (%rdx, %r11, 8), %xmm0, %xmm3   /* xmm0 still holds tmp[i] */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %r11, 8)
    addq    $1, %r11
    cmpq    %rsi, %r11
    jl      .Lupd_rem
.Lupd_done:

    /* advance A row pointer by one row: rdx += 8*n */
    leaq    (%rdx, %rsi, 8), %rdx
    addq    $1, %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lret:
    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
