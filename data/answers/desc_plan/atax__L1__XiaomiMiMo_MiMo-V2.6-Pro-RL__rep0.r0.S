/*
 * atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V AMD64:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * y[0..n) = 0
 * for i = 0 .. m-1:
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     for j = 0 .. n-1:  y[j] += A[i][j] * tmp[i]
 *
 * GNU as, AT&T syntax.  AVX (256-bit) + AVX scalar only (no AVX-512, no FMA).
 * Leaf function: no calls, no stack frame.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* persistent state ------------------------------------------------ */
        /* rdi = remaining row counter (counts down from m)                  */
        /* rsi = n, never clobbered                                          */
        movq    %rdx, %r13          /* r13 = Arow  (address of row i)        */
        movq    %rcx, %rbx          /* rbx = x0    (base of x)               */
        movq    %r8,  %r12          /* r12 = y0    (base of y)               */
        movq    %r9,  %r14          /* r14 = ptr to tmp[i]                   */

        /* ---------------- Phase 0: zero all of y ------------------------ */
        vxorpd  %ymm0, %ymm0, %ymm0

        movq    %rsi, %rax
        shrq    $2, %rax            /* blocks = n >> 2 */
        movq    %r12, %rdx          /* scan pointer over y */
        testq   %rax, %rax
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rdx)       /* unaligned store, 32 bytes */
        addq    $32, %rdx
        decq    %rax
        jnz     .Lzero_vec

.Lzero_tail:
        movq    %rsi, %rax
        andq    $3, %rax            /* tail = n & 3 */
        testq   %rax, %rax
        jz      .Lafter_zero
        movq    %rsi, %rcx
        andq    $-4, %rcx
        leaq    (%r12,%rcx,8), %rdx /* start of element (n & ~3) */
.Lzero_scalar:
        vmovsd  %xmm0, (%rdx)       /* exactly 8 bytes */
        addq    $8, %rdx
        decq    %rax
        jnz     .Lzero_scalar
.Lafter_zero:

        /* ---------------- outer row loop -------------------------------- */
        testq   %rdi, %rdi
        jz      .Ldone

.Lrow:
        /* -------- Phase A: tmp[i] = dot(row i of A, x) ------------------ */
        /* always zero the accumulators so n < 4 sums into 0.0             */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r13, %rcx          /* scan over Arow */
        movq    %rbx, %rdx          /* scan over x    */

        movq    %rsi, %rax
        shrq    $4, %rax            /* a = n >> 4  (blocks of 16) */
        testq   %rax, %rax
        jz      .Ldot_blocks

        /* unrolled 16-wide block: 4 independent 4-lane accumulators        */
.Ldot_super:
        vmovupd (%rcx), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rcx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rcx), %ymm4
        vmovupd 64(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rcx), %ymm4
        vmovupd 96(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rcx
        addq    $128, %rdx
        decq    %rax
        jnz     .Ldot_super

.Ldot_blocks:
        movq    %rsi, %rax
        shrq    $2, %rax
        andq    $3, %rax            /* b = (n >> 2) & 3  (blocks of 4) */
        testq   %rax, %rax
        jz      .Ldot_reduce
.Ldot_block:
        vmovupd (%rcx), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jnz     .Ldot_block

        /* horizontal reduction of the 4 accumulators into xmm0 lane 0     */
.Ldot_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* lane0 = total */

        /* scalar tail: columns [n & ~3, n) */
        movq    %rsi, %rax
        andq    $3, %rax                /* c = n & 3 */
        testq   %rax, %rax
        jz      .Ldot_store
.Ldot_scalar:
        vmovsd  (%rcx), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rax
        jnz     .Ldot_scalar

.Ldot_store:
        vmovsd  %xmm0, (%r14)           /* tmp[i] = total */

        /* -------- Phase B: y[j] += A[i][j] * tmp[i] -------------------- */
        vbroadcastsd (%r14), %ymm6      /* AVX: m64 -> ymm (all 4 lanes)  */

        movq    %r13, %rcx              /* scan over Arow */
        movq    %r12, %rdx              /* scan over y    */

        movq    %rsi, %rax
        shrq    $2, %rax                /* blocks = n >> 2 */
        testq   %rax, %rax
        jz      .Ly_tail
.Ly_vec:
        vmovupd (%rcx), %ymm4           /* A[i][4k..4k+3] */
        vmovupd (%rdx), %ymm5           /* y[4k..4k+3]    */
        vmulpd  %ymm6, %ymm4, %ymm4     /* A * tmp[i]     */
        vaddpd  %ymm5, %ymm4, %ymm4     /* + y            */
        vmovupd %ymm4, (%rdx)           /* store back     */
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jnz     .Ly_vec

.Ly_tail:
        movq    %rsi, %rax
        andq    $3, %rax                /* tail = n & 3 */
        testq   %rax, %rax
        jz      .Lrow_end
.Ly_scalar:
        vmovsd  (%rcx), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm6, %xmm4, %xmm4     /* tmp[i] is in lane 0 of ymm6 */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx)
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rax
        jnz     .Ly_scalar

        /* -------- Phase C: advance to next row -------------------------- */
.Lrow_end:
        /* rcx has walked exactly n elements past r13 -> next row of A     */
        movq    %rcx, %r13
        addq    $8, %r14                /* next tmp[i+1] */
        decq    %rdi                    /* one more row done */
        jnz     .Lrow

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
