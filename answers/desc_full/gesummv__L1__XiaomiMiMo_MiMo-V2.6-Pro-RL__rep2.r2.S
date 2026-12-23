/*  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y)
 *
 *  System V AMD64:  rdi = n, xmm0 = alpha, xmm1 = beta,
 *                   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 *  A and B are n x n row-major matrices (row stride = 8n bytes).
 *  tmp, x, y are n-element vectors (element stride = 8 bytes).
 *
 *  Only SSE2/AVX/AVX2 instructions are used (no AVX-512), and no other
 *  function is called.
 *
 *  Register usage:
 *     rbx  = n
 *     r10  = 8n          matrix row stride
 *     r12  = A row base  (advances by 8n per row)
 *     r13  = B row base  (advances by 8n per row)
 *     r14  = x base      (unchanged; x is re-read for every row)
 *     r15  = rows left
 *     rsi  = tmp[i]      (advances by 8 per row)
 *     rdx  = y[i]        (advances by 8 per row)
 *     rdi/rax/rcx = walking pointers over the current rows of A / B / x
 *     r11, r8, r9 = inner loop counters (16-elem, 4-elem, scalar)
 *     xmm0 = alpha, xmm1 = beta (kept untouched)
 *     ymm7..ymm10 = A-dot accumulators (4 lanes x 4 blocks)
 *     ymm11..ymm14 = B-dot accumulators
 *     ymm5/ymm6    = scalar-tail sums, ymm2..ymm4 = scratch
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* n                          */
        leaq    (,%rdi,8), %r10         /* matrix row stride = 8*n    */
        movq    %rsi, %r12              /* A base                     */
        movq    %rdx, %r13              /* B base                     */
        movq    %rcx, %rsi              /* &tmp[0]                    */
        movq    %r8,  %r14              /* x base (never changes)     */
        movq    %r9,  %rdx              /* &y[0]                      */
        movq    %rdi, %r15              /* rows remaining             */

        testq   %r15, %r15
        je      .Ldone

        .p2align 4
.Lrow_loop:
        /* clear all accumulators                                   */
        vxorpd  %ymm5,  %ymm5,  %ymm5    /* scalar tail sum A        */
        vxorpd  %ymm6,  %ymm6,  %ymm6    /* scalar tail sum B        */
        vxorpd  %ymm7,  %ymm7,  %ymm7    /* accA0                    */
        vxorpd  %ymm8,  %ymm8,  %ymm8    /* accA1                    */
        vxorpd  %ymm9,  %ymm9,  %ymm9    /* accA2                    */
        vxorpd  %ymm10, %ymm10, %ymm10   /* accA3                    */
        vxorpd  %ymm11, %ymm11, %ymm11   /* accB0                    */
        vxorpd  %ymm12, %ymm12, %ymm12   /* accB1                    */
        vxorpd  %ymm13, %ymm13, %ymm13   /* accB2                    */
        vxorpd  %ymm14, %ymm14, %ymm14   /* accB3                    */

        movq    %r12, %rdi              /* walk A                    */
        movq    %r13, %rax              /* walk B                    */
        movq    %r14, %rcx              /* walk x                    */

        movq    %rbx, %r11
        shrq    $4, %r11                /* n / 16                    */
        testq   %r11, %r11
        je      .Ltail4_init

        .p2align 4
.Lloop16:
        /* ---- block 0 (4 doubles) ---- */
        vmovupd (%rcx), %ymm2
        vmovupd (%rdi), %ymm3
        vmovupd (%rax), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm7,  %ymm7
        vaddpd  %ymm4, %ymm11, %ymm11

        /* ---- block 1 ---- */
        vmovupd 32(%rcx), %ymm2
        vmovupd 32(%rdi), %ymm3
        vmovupd 32(%rax), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm8,  %ymm8
        vaddpd  %ymm4, %ymm12, %ymm12

        /* ---- block 2 ---- */
        vmovupd 64(%rcx), %ymm2
        vmovupd 64(%rdi), %ymm3
        vmovupd 64(%rax), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm9,  %ymm9
        vaddpd  %ymm4, %ymm13, %ymm13

        /* ---- block 3 ---- */
        vmovupd 96(%rcx), %ymm2
        vmovupd 96(%rdi), %ymm3
        vmovupd 96(%rax), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm10, %ymm10
        vaddpd  %ymm4, %ymm14, %ymm14

        addq    $128, %rdi
        addq    $128, %rax
        addq    $128, %rcx
        decq    %r11
        jne     .Lloop16

.Ltail4_init:
        movq    %rbx, %r8
        shrq    $2, %r8
        andq    $3, %r8                 /* remaining 4-element blocks */
        testq   %r8, %r8
        je      .Lsc_init

        .p2align 4
.Lloop4:
        vmovupd (%rcx), %ymm2
        vmovupd (%rdi), %ymm3
        vmovupd (%rax), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm7,  %ymm7    /* folded into accA0        */
        vaddpd  %ymm4, %ymm11, %ymm11   /* folded into accB0        */
        addq    $32, %rdi
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r8
        jne     .Lloop4

.Lsc_init:
        movq    %rbx, %r9
        andq    $3, %r9                 /* scalar remainder (0..3)   */
        testq   %r9, %r9
        je      .Lreduce

        .p2align 4
.Lloop1:
        vmovsd  (%rcx), %xmm2
        vmovsd  (%rdi), %xmm3
        vmovsd  (%rax), %xmm4
        vmulsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %rdi
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jne     .Lloop1

.Lreduce:
        /* ---- horizontal reduction of the A sum ---- */
        vaddpd  %ymm8,  %ymm7, %ymm7
        vaddpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm7, %ymm7
        vaddpd  %ymm5,  %ymm7, %ymm7    /* + scalar tail (lanes 1-3 = 0) */
        vextractf128 $1, %ymm7, %xmm8
        vaddpd  %xmm8, %xmm7, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm7     /* xmm7 = sum_j A[i][j]*x[j] */
        vmovsd  %xmm7, (%rsi)           /* tmp[i]                    */

        /* ---- horizontal reduction of the B sum ---- */
        vaddpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm14, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm11, %ymm11
        vaddpd  %ymm6,  %ymm11, %ymm11
        vextractf128 $1, %ymm11, %xmm8
        vaddpd  %xmm8, %xmm11, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm11    /* xmm11 = sum_j B[i][j]*x[j] */

        /* ---- y[i] = alpha * tmp[i] + beta * (B row dot) ---- */
        vmulsd  %xmm0, %xmm7,  %xmm8
        vmulsd  %xmm1, %xmm11, %xmm9
        vaddsd  %xmm9, %xmm8,  %xmm8
        vmovsd  %xmm8, (%rdx)

        /* ---- next row: next matrix rows (stride 8n),
                 next vector elements (stride 8) ---- */
        addq    %r10, %r12
        addq    %r10, %r13
        addq    $8,   %rsi
        addq    $8,   %rdx
        decq    %r15
        jne     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
