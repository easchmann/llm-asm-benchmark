/*
 * atax:  y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * A is m x n, row-major: A[i*n + j]
 * x, y have n doubles; tmp has m doubles (scratch).
 *
 * System V AMD64 ABI:  m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
 *
 * Implementation: two passes, unaligned vector accesses, AVX2 (4 doubles).
 *
 *   pass 1 : tmp[i] = sum_j A[i,j]*x[j]        (dot product per row)
 *   zero   : y[0..n) = 0
 *   pass 2 : y[j] += tmp[i]*A[i,j]             (broadcast axpy per row)
 *
 * In both passes the A pointer walks the row linearly, so exactly 8*n
 * bytes are consumed per row and no i*n multiplication is ever needed.
 * The inner tails handle n & 3 with 16-byte / 8-byte steps.
 *
 * Notes w.r.t. the plan: no change was needed; the reduction of the four
 * partial sums and the tail accumulators is done strictly with VEX-encoded
 * instructions and `vzeroupper` is executed before returning.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        /* ---- prologue: save callee-saved registers ---- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- keep the arguments in callee-saved registers ---- */
        movq    %rdi, %r15              /* r15 = m */
        movq    %rsi, %rbx              /* rbx = n */
        movq    %rdx, %r12              /* r12 = A */
        /* %rcx keeps x through pass 1 (volatile, but nothing is called) */
        movq    %r8,  %r14              /* r14 = y */
        movq    %r9,  %r13              /* r13 = tmp */

        /* ==================== PASS 1: tmp = A*x ==================== */
        movq    %r12, %rdx              /* walking A pointer */
        movq    %r13, %r9               /* walking tmp pointer */
        movq    %r15, %rdi              /* row counter = m */

.Lrow1:
        movq    %rcx, %r10              /* restart x at every row */
        vxorpd  %ymm5, %ymm5, %ymm5     /* 4-lane accumulator */
        vxorpd  %xmm7, %xmm7, %xmm7     /* tail accumulator */

        movq    %rbx, %rsi
        shrq    $2, %rsi                /* V = n >> 2 */
        jz      .Ltail1

.Lvec1:
        vmovupd (%r10), %ymm0           /* x[j..j+3]   */
        vmovupd (%rdx), %ymm1           /* A[i,j..j+3] */
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5
        addq    $32, %r10
        addq    $32, %rdx
        decq    %rsi
        jnz     .Lvec1

.Ltail1:
        testb   $2, %bl                 /* n & 2 ? */
        jz      .L1scalar
        vmovupd (%r10), %xmm0
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = sum of the 2 products */
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $16, %r10
        addq    $16, %rdx

.L1scalar:
        testb   $1, %bl                 /* n & 1 ? */
        jz      .Lreduce1
        vmovsd  (%r10), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $8, %r10
        addq    $8, %rdx

.Lreduce1:
        /* ymm5 = [a0 a1 a2 a3]  ->  scalar sum + tail */
        vextractf128 $1, %ymm5, %xmm0           /* [a2 a3]        */
        vaddpd  %xmm0, %xmm5, %xmm0             /* [a0+a2, a1+a3] */
        vaddsd  %xmm0, %xmm7, %xmm7             /* + (a0+a2)      */
        vunpckhpd %xmm0, %xmm0, %xmm1           /* [a1+a3 ...]    */
        vaddsd  %xmm1, %xmm7, %xmm7             /* + (a1+a3)      */

        vmovsd  %xmm7, (%r9)            /* tmp[i] = dot product */
        addq    $8, %r9
        decq    %rdi
        jnz     .Lrow1

        /* ================= PASS 1b: zero y (length n) =============== */
        movq    %r14, %r10
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbx, %rsi
        shrq    $2, %rsi
        jz      .Lztail

.Lzvec:
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        decq    %rsi
        jnz     .Lzvec

.Lztail:
        testb   $2, %bl
        jz      .Lzscalar
        vmovupd %xmm0, (%r10)           /* 16 zero bytes */
        addq    $16, %r10

.Lzscalar:
        testb   $1, %bl
        jz      .Lpass2
        vmovsd  %xmm0, (%r10)           /* 8 zero bytes */

        /* ==================== PASS 2: y += tmp*A =================== */
.Lpass2:
        movq    %r12, %rdx              /* restart at A */
        movq    %r13, %r9               /* restart at tmp */
        movq    %r15, %rdi              /* row counter = m */

.Lrow2:
        vbroadcastsd (%r9), %ymm3       /* s = tmp[i] in all 4 lanes */
        addq    $8, %r9

        movq    %r14, %r10              /* restart y at every row */
        movq    %rbx, %rsi
        shrq    $2, %rsi
        jz      .Ltail2

.Lvec2:
        vmovupd (%rdx), %ymm1           /* A[i,j..j+3] */
        vmulpd  %ymm3, %ymm1, %ymm1     /* s * A       */
        vmovupd (%r10), %ymm2           /* y[j..j+3]   */
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r10)
        addq    $32, %rdx
        addq    $32, %r10
        decq    %rsi
        jnz     .Lvec2

.Ltail2:
        testb   $2, %bl
        jz      .L2scalar
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm3, %xmm1, %xmm1
        vmovupd (%r10), %xmm2
        vaddpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%r10)
        addq    $16, %rdx
        addq    $16, %r10

.L2scalar:
        testb   $1, %bl
        jz      .Lnext2
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%r10), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
        addq    $8, %rdx
        addq    $8, %r10

.Lnext2:
        decq    %rdi
        jnz     .Lrow2

        /* ==================== epilogue ==================== */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
