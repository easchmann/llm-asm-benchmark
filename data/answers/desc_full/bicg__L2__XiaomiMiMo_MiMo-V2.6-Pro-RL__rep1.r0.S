/*
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is n x m, row major (A[i*m + j]).
 *  Computes   s[j] = sum_i A[i][j] * r[i]     (j = 0 .. m-1)
 *             q[i] = sum_j A[i][j] * p[j]     (i = 0 .. n-1)
 *
 *  Strategy: one single pass over A in row major order.
 *    for i = 0 .. n-1
 *        broadcast r[i] in a vector register
 *        for j = 0 .. m-1, vectorised by 4 doubles (AVX):
 *              s[j] += A[i][j] * r[i]
 *              qacc  += A[i][j] * p[j]
 *        q[i] = horizontal sum of the q accumulators
 *
 *  Register map (System V):
 *    rdi = m          (saved in r12)
 *    rsi = n          (loop counter)
 *    rdx = A          (running pointer to first column of current row)
 *    rcx = s          (saved in r14)
 *    r8  = q          (running pointer in rbx)
 *    r9  = p          (base, never moves)
 *    16(%rbp) = r     (running pointer in r15)
 *
 *  Vector registers:
 *    ymm3            : broadcast of r[i]
 *    ymm4..ymm7      : 4 accumulators for q[i]
 *    ymm0..ymm2      : temporaries
 *    xmm8            : accumulator for the scalar tail of q[i]
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = m            */
        movq    %rcx, %r14              /* r14 = s            */
        movq    %r8,  %rbx              /* rbx = q (running)  */
        movq    16(%rbp), %r15          /* r15 = r (running)  */

        /* ---------------------------------------------------------- */
        /* s := 0 (its input contents are undefined)                   */
        /* ---------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %r10
        movq    %r12, %r11
.Lzero_vec:
        cmpq    $4, %r11
        jb      .Lzero_tail
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %r11
        jmp     .Lzero_vec
.Lzero_tail:
        testq   %r11, %r11
        jz      .Lzero_done
.Lzero_scal:
        movq    $0, (%r10)
        addq    $8, %r10
        decq    %r11
        jnz     .Lzero_scal
.Lzero_done:

        /* ============================ row loop ==================== */
.Lrow:
        testq   %rsi, %rsi
        jz      .Lreturn

        vbroadcastsd (%r15), %ymm3      /* ymm3 = r[i] * ones        */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator   */

        movq    %rdx, %rdi              /* walk over the row of A    */
        movq    %r14, %r10              /* walk over s               */
        movq    %r9,  %r11              /* walk over p               */
        movq    %r12, %rcx              /* j counter = m             */

        /* ---- 4 x 4-wide unrolled loop (16 columns per pass) ---- */
.Lvec16:
        subq    $16, %rcx
        jb      .Lvec16_end

        /* j + 0 */
        vmovupd  0(%rdi), %ymm0         /* A[i][j]      */
        vmovupd  0(%r10), %ymm1         /* s[j]         */
        vmulpd   %ymm3, %ymm0, %ymm2    /* A * r[i]     */
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, 0(%r10)         /* s[j] += ...  */
        vmovupd  0(%r11), %ymm1         /* p[j]         */
        vmulpd   %ymm1, %ymm0, %ymm0    /* A * p[j]     */
        vaddpd   %ymm0, %ymm4, %ymm4    /* qacc0 += ... */

        /* j + 4 */
        vmovupd  32(%rdi), %ymm0
        vmovupd  32(%r10), %ymm1
        vmulpd   %ymm3, %ymm0, %ymm2
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, 32(%r10)
        vmovupd  32(%r11), %ymm1
        vmulpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm5, %ymm5

        /* j + 8 */
        vmovupd  64(%rdi), %ymm0
        vmovupd  64(%r10), %ymm1
        vmulpd   %ymm3, %ymm0, %ymm2
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, 64(%r10)
        vmovupd  64(%r11), %ymm1
        vmulpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm6, %ymm6

        /* j + 12 */
        vmovupd  96(%rdi), %ymm0
        vmovupd  96(%r10), %ymm1
        vmulpd   %ymm3, %ymm0, %ymm2
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, 96(%r10)
        vmovupd  96(%r11), %ymm1
        vmulpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm7, %ymm7

        addq    $128, %rdi
        addq    $128, %r10
        addq    $128, %r11
        jmp     .Lvec16
.Lvec16_end:
        addq    $16, %rcx

        /* ---- 4-wide loop (4 columns per pass) ---- */
.Lvec4:
        subq    $4, %rcx
        jb      .Lvec4_end

        vmovupd  0(%rdi), %ymm0
        vmovupd  0(%r10), %ymm1
        vmulpd   %ymm3, %ymm0, %ymm2
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, 0(%r10)
        vmovupd  0(%r11), %ymm1
        vmulpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm4, %ymm4

        addq    $32, %rdi
        addq    $32, %r10
        addq    $32, %r11
        jmp     .Lvec4
.Lvec4_end:
        addq    $4, %rcx

        /* ---- scalar tail (0..3 columns) ---- */
.Lscalar:
        testq   %rcx, %rcx
        jz      .Lreduce

        vmovsd  (%rdi), %xmm0           /* A[i][j]       */
        vmulsd  %xmm3, %xmm0, %xmm1     /* A * r[i]      */
        vaddsd  (%r10), %xmm1, %xmm1    /* s[j] + ...    */
        vmovsd  %xmm1, (%r10)
        vmulsd  (%r11), %xmm0, %xmm0    /* A * p[j]      */
        vaddsd  %xmm0, %xmm8, %xmm8     /* scalar qacc   */

        addq    $8, %rdi
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jmp     .Lscalar

        /* ---- horizontal reduction of q and store ---- */
.Lreduce:
        vaddpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm7, %ymm6, %ymm6
        vaddpd   %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd   %xmm5, %xmm4, %xmm4
        vhaddpd  %xmm4, %xmm4, %xmm4
        vaddsd   %xmm8, %xmm4, %xmm4
        vmovsd   %xmm4, (%rbx)

        leaq    (%rdx, %r12, 8), %rdx   /* next row of A */
        addq    $8, %r15                /* r++           */
        addq    $8, %rbx                /* q++           */
        decq    %rsi
        jmp     .Lrow

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
