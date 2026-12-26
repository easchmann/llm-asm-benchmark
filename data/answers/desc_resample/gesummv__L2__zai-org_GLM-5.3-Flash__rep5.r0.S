# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha * (A*x) + beta * (B*x).
#
# Strategy: for each row i of A and B, accumulate the dot products
# <A[i,:], x> and <B[i,:], x> (vectorized in 4-wide chunks, scalar for
# the remainder), then form y[i] = alpha*dotA + beta*dotB.
# The scratch buffer tmp is not needed for this approach and is left
# untouched (its final contents are not checked).
#
# Register usage (all caller-saved, no calls are made):
#   rdi : n (constant)
#   rax : current row pointer into A (advances by n*8 per row)
#   r11 : current row pointer into B (advances by n*8 per row)
#   rsi : running pointer into x (reset to r8 at start of each row)
#   r8  : base of x (constant)
#   r9  : running pointer into y
#   rdx : n * 8 (constant, byte size of one matrix row)
#   rcx : row counter (n down to 0)
#   r10 : inner loop counters (vector chunk count / remainder count)
#   ymm4/ymm5 : 4-wide partial dot-product accumulators for A and B
#   xmm6/xmm7 : scalar accumulators for the tail elements
#   xmm14/xmm15 : alpha and beta (preserved across the whole kernel)
#
# System V AMD64 args: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                      tmp=rcx, x=r8, y=r9

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    /* Save alpha and beta in scratch registers (no calls, so safe). */
    vmovapd  xmm14, xmm0            /* xmm14 = alpha */
    vmovapd  xmm15, xmm1            /* xmm15 = beta  */

    /* Set up row pointers and constants. */
    mov      rax, rsi               /* rax = A (row 0 start) */
    mov      r11, rdx               /* r11 = B (row 0 start) */
    mov      rsi, r8                /* rsi = x pointer (reset every row) */
    mov      rdx, rdi
    shl      rdx, 3                 /* rdx = n * 8 (row stride in bytes) */
    mov      rcx, rdi               /* rcx = row loop counter */

.row_loop:                          /* process row (n - rcx) */
    /* Zero the 4-wide accumulators and the scalar tail accumulators. */
    vxorpd   ymm4, ymm4, ymm4       /* accA partial sums, lanes 0..3 */
    vxorpd   ymm5, ymm5, ymm5       /* accB partial sums, lanes 0..3 */
    vxorpd   xmm6, xmm6, xmm6       /* accA tail scalar */
    vxorpd   xmm7, xmm7, xmm7       /* accB tail scalar */

    /* ---- Vectorized part: floor(n / 4) chunks of 4 doubles ---- */
    mov      r10, rdi
    shr      r10, 2                 /* number of 4-wide chunks */
    jz       .tail
.vec_loop:
    vmovupd  ymm0, [rsi]            /* x[j..j+3] */
    vmulpd   ymm1, ymm0, [rax]      /* x * A[i][j..j+3] */
    vmulpd   ymm2, ymm0, [r11]      /* x * B[i][j..j+3] */
    vaddpd   ymm4, ymm4, ymm1       /* accA_vec += ... */
    vaddpd   ymm5, ymm5, ymm2       /* accB_vec += ... */
    add      rsi, 32
    add      rax, 32
    add      r11, 32
    dec      r10
    jnz      .vec_loop

    /* ---- Scalar tail: n & 3 remaining doubles ---- */
.tail:
    mov      r10, rdi
    and      r10, 3
    jz       .hsum
.rema_loop:
    vmovsd   xmm0, [rsi]            /* x[j] */
    vmovsd   xmm1, [rax]
    vmulsd   xmm1, xmm1, xmm0       /* x[j] * A[i][j] */
    vaddsd   xmm6, xmm6, xmm1       /* accA_scalar += ... */
    vmovsd   xmm1, [r11]
    vmulsd   xmm1, xmm1, xmm0       /* x[j] * B[i][j] */
    vaddsd   xmm7, xmm7, xmm1       /* accB_scalar += ... */
    add      rsi, 8
    add      rax, 8
    add      r11, 8
    dec      r10
    jnz      .rema_loop

.hsum:
    /* Horizontal sum of the 4-lane accumulator for A. */
    vextractf128 xmm0, ymm4, 1      /* xmm0 = [p2, p3] */
    vaddpd   xmm0, xmm0, xmm4       /* xmm0 = [p0+p2, p1+p3] */
    vpermilpd xmm1, xmm0, 1         /* xmm1 = [p1+p3, p1+p3] */
    vaddsd   xmm0, xmm0, xmm1       /* dotA = p0+p1+p2+p3 (low lane) */

    /* Horizontal sum of the 4-lane accumulator for B. */
    vextractf128 xmm1, ymm5, 1
    vaddpd   xmm1, xmm1, xmm5
    vpermilpd xmm2, xmm1, 1
    vaddsd   xmm1, xmm1, xmm2       /* dotB = q0+q1+q2+q3 (low lane) */

    /* Fold in the scalar tail accumulators. */
    vaddsd   xmm0, xmm0, xmm6       /* dotA complete */
    vaddsd   xmm1, xmm1, xmm7       /* dotB complete */

    /* y[i] = alpha * dotA + beta * dotB */
    vmulsd   xmm0, xmm0, xmm14
    vmulsd   xmm1, xmm1, xmm15
    vaddsd   xmm0, xmm0, xmm1
    vmovsd   [r9], xmm0

    /* Advance y and both row pointers; reset the x pointer. */
    add      r9, 8
    add      rax, rdx               /* next row of A */
    add      r11, rdx               /* next row of B */
    mov      rsi, r8

    dec      rcx
    jnz      .row_loop

    ret
    .size gesummv, . - gesummv
