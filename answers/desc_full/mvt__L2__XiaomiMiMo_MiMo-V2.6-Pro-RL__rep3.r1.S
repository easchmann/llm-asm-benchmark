/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]        (x1 += A * y_1)
 *   x2[j] += sum_i A[i][j] * y_2[i]        (x2 += A^T * y_2)
 *
 * A is an n x n matrix stored row-major, element (i,j) = A[i*n + j].
 *
 * Strategy: one streaming pass over the rows of A.  For row i
 *   - the row is dotted with y_1 and the result is added to x1[i]
 *   - the row, scaled by y_2[i], is added to x2 (this is exactly A^T y_2)
 * Inner loops work on 4 doubles at a time (AVX, 256 bit); the main loop is
 * unrolled 4x (16 doubles per iteration, 4 independent accumulator chains),
 * followed by a 4-wide loop and a scalar tail.
 *
 * System V ABI: n=%rdi, x1=%rsi, x2=%rdx, y_1=%rcx, y_2=%r8, A=%r9
 * Only VEX-encoded (AVX) floating point instructions are used; no FMA,
 * no AVX-512, no calls to other functions.
 *
 * NOTE ON THE FIX: VEX.128-encoded scalar instructions (vaddsd, vmulsd, ...)
 * zero bits MAXVL-1:128 of their destination, i.e. lanes 2 and 3 of the
 * corresponding YMM register.  Accumulating the scalar tail directly into
 * %xmm0 therefore destroyed the partial sums held in %ymm0 lanes 2..3.
 * The tail now accumulates into its own register (%xmm14), which is merged
 * into x1[i] only after the vector accumulators have been reduced.
 */
        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              /* rbx = n                          */
        cmpq    $1, %rbx
        jl      .Lexit                  /* nothing to do if n < 1           */

        leaq    (,%rbx,8), %rbp         /* rbp = 8*n = row stride in bytes  */
        movq    %rbx, %r12
        andq    $-16, %r12              /* r12 = n & ~15   (16-wide limit)  */
        movq    %rbx, %r13
        andq    $-4,  %r13              /* r13 = n & ~3    (4-wide limit)   */
        movq    %rbx, %r14              /* r14 = rows left                  */

        .p2align 4
.Lrow:
        vxorpd  %ymm0,  %ymm0,  %ymm0   /* dot product accumulators         */
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm14, %ymm14, %ymm14 /* scalar tail accumulator          */
        vbroadcastsd (%r8), %ymm15      /* ymm15 = y_2[i] in all lanes      */
        xorl    %r11d, %r11d            /* j = 0                            */

        cmpq    %r12, %r11
        jae     .Lbody4                 /* n < 16: skip the 16-wide loop    */

        .p2align 4
.Lbody16:
        /* ---- 16 doubles per iteration, 4 accumulator chains -------- */

        /* chunk 0 -> %ymm0 */
        vmovupd         (%r9,%r11,8),        %ymm4
        vmulpd          (%rcx,%r11,8),       %ymm4, %ymm8
        vaddpd          %ymm8,               %ymm0, %ymm0
        vmulpd          %ymm15,              %ymm4, %ymm9
        vaddpd          (%rdx,%r11,8),       %ymm9, %ymm9
        vmovupd         %ymm9,               (%rdx,%r11,8)

        /* chunk 1 -> %ymm1 */
        vmovupd         32(%r9,%r11,8),      %ymm4
        vmulpd          32(%rcx,%r11,8),     %ymm4, %ymm8
        vaddpd          %ymm8,               %ymm1, %ymm1
        vmulpd          %ymm15,              %ymm4, %ymm9
        vaddpd          32(%rdx,%r11,8),     %ymm9, %ymm9
        vmovupd         %ymm9,               32(%rdx,%r11,8)

        /* chunk 2 -> %ymm2 */
        vmovupd         64(%r9,%r11,8),      %ymm4
        vmulpd          64(%rcx,%r11,8),     %ymm4, %ymm8
        vaddpd          %ymm8,               %ymm2, %ymm2
        vmulpd          %ymm15,              %ymm4, %ymm9
        vaddpd          64(%rdx,%r11,8),     %ymm9, %ymm9
        vmovupd         %ymm9,               64(%rdx,%r11,8)

        /* chunk 3 -> %ymm3 */
        vmovupd         96(%r9,%r11,8),      %ymm4
        vmulpd          96(%rcx,%r11,8),     %ymm4, %ymm8
        vaddpd          %ymm8,               %ymm3, %ymm3
        vmulpd          %ymm15,              %ymm4, %ymm9
        vaddpd          96(%rdx,%r11,8),     %ymm9, %ymm9
        vmovupd         %ymm9,               96(%rdx,%r11,8)

        addq    $16, %r11
        cmpq    %r12, %r11
        jb      .Lbody16

        .p2align 4
.Lbody4:
        cmpq    %r13, %r11
        jae     .Ltail

        .p2align 4
.Lbody4_loop:
        vmovupd         (%r9,%r11,8),        %ymm4
        vmulpd          (%rcx,%r11,8),       %ymm4, %ymm8
        vaddpd          %ymm8,               %ymm0, %ymm0
        vmulpd          %ymm15,              %ymm4, %ymm9
        vaddpd          (%rdx,%r11,8),       %ymm9, %ymm9
        vmovupd         %ymm9,               (%rdx,%r11,8)
        addq    $4, %r11
        cmpq    %r13, %r11
        jb      .Lbody4_loop

.Ltail:
        cmpq    %rbx, %r11
        jae     .Lreduce

        .p2align 4
.Ltail_loop:
        vmovsd  (%r9,%r11,8),          %xmm4     /* A[i][j]                */
        vmovsd  (%rcx,%r11,8),         %xmm5     /* y_1[j]                 */
        vmulsd  %xmm5,                 %xmm4, %xmm8
        vaddsd  %xmm8,                 %xmm14, %xmm14 /* x1 acc: %xmm14!  */
        vmulsd  %xmm15,                %xmm4, %xmm9   /* A[i][j]*y_2[i]    */
        vaddsd  (%rdx,%r11,8),         %xmm9, %xmm9
        vmovsd  %xmm9,                 (%rdx,%r11,8)  /* x2[j] += ...      */
        incq    %r11
        cmpq    %rbx, %r11
        jb      .Ltail_loop

.Lreduce:
        /* horizontal sum of %ymm0..%ymm3, then the scalar tail part      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm14, %xmm0, %xmm0            /* add scalar tail sum    */
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

        addq    $8, %rsi                        /* x1++                   */
        addq    $8, %r8                         /* y_2++                  */
        addq    %rbp, %r9                       /* A += one row           */
        decq    %r14
        jnz     .Lrow

        vzeroupper
.Lexit:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
