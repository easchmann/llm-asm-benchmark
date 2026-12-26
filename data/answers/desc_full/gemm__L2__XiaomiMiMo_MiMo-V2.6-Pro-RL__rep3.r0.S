/* ---------------------------------------------------------------
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   C (ni x nj) = alpha * A (ni x nk) * B (nk x nj) + beta * C (ni x nj)
 *   all matrices are row-major arrays of C doubles
 *
 * System V AMD64 ABI entry state:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Implementation:
 *   rows are processed in blocks of 4, columns in blocks of 8.
 *   k4x8 kernel : 4 rows x 8 cols   (8 ymm accumulators)
 *   k1x8 kernel : 1 row  x 8 cols   (2 ymm accumulators)
 *   k4x4 kernel : 4 rows x 4 cols   (4 ymm accumulators)
 *   k1x4 kernel : 1 row  x 4 cols   (1 ymm accumulator)
 *   remaining 1..3 columns are done with a scalar dot product.
 *   Only caller-saved registers are used; no calls are made.
 * --------------------------------------------------------------- */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        subq    $256, %rsp

        movq    %rdi,  0(%rsp)          /* ni               */
        movq    %rsi,  8(%rsp)          /* nj               */
        movq    %rdx, 16(%rsp)          /* nk               */
        movq    %rcx, 24(%rsp)          /* C                */
        movq    %r8,  32(%rsp)          /* A                */
        movq    %r9,  40(%rsp)          /* B                */
        movsd   %xmm0, 48(%rsp)         /* alpha            */
        movsd   %xmm1, 56(%rsp)         /* beta             */

        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, 64(%rsp)          /* cs = 8*nj : row step of B and C */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, 72(%rsp)          /* as = 8*nk : row step of A       */

        movq    %rdi, 104(%rsp)         /* rows_rem = ni */
        movq    32(%rsp), %rax
        movq    %rax, 80(%rsp)          /* A_block = &A[i][0] */
        movq    24(%rsp), %rax
        movq    %rax, 88(%rsp)          /* C_block = &C[i][0] */

/* ===================== row blocks of up to 4 rows ================== */
.Lrowloop:
        movq    104(%rsp), %rax
        testq   %rax, %rax
        jz      .Ldone
        movq    %rax, %rdx
        cmpq    $4, %rdx
        jle     .Lrn_small
        movq    $4, %rdx
.Lrn_small:
        movq    %rdx, 120(%rsp)         /* rn = 1..4 */

        movq    8(%rsp), %rax
        movq    %rax, 112(%rsp)         /* cols_rem = nj          */
        movq    40(%rsp), %rax
        movq    %rax, 96(%rsp)          /* B_col = &B[0][j]       */
        movq    88(%rsp), %rax
        movq    %rax, 128(%rsp)         /* C_cur = &C[i][j]       */

/* ========================= column blocks ========================== */
.Lcolloop:
        movq    112(%rsp), %rax
        testq   %rax, %rax
        jz      .Lrownext
        cmpq    $8, %rax
        jl      .Lcol_w4

        /* ------------------------- 8 columns ------------------------ */
        movq    120(%rsp), %rax
        cmpq    $4, %rax
        je      .Lw8_r4

        /* rn < 4 : one row at a time, 8 columns */
        movq    128(%rsp), %rdx         /* C row pointer  */
        movq    80(%rsp), %rsi          /* A row pointer  */
        movq    96(%rsp), %r9           /* B column block */
        movq    %rax, 136(%rsp)         /* row counter    */
.Lw8_rows:
        movq    %rsi, %r10              /* &A[row][0]     */
        movq    %r9,  %r11              /* &B[0][j]       */
        movq    64(%rsp), %rcx          /* cs             */
        movq    16(%rsp), %rax          /* nk             */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        .p2align 4
.Lk1x8:
        vbroadcastsd (%r10), %ymm8
        vmovupd  (%r11), %ymm9
        vmovupd  32(%r11), %ymm10
        vmulpd   %ymm9, %ymm8, %ymm11
        vaddpd   %ymm11, %ymm0, %ymm0
        vmulpd   %ymm10, %ymm8, %ymm12
        vaddpd   %ymm12, %ymm1, %ymm1
        addq    $8, %r10
        addq    %rcx, %r11
        decq    %rax
        jnz     .Lk1x8

        vbroadcastsd 48(%rsp), %ymm8
        vbroadcastsd 56(%rsp), %ymm9
        vmulpd   %ymm8, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm1, %ymm1
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)
        vmovupd  32(%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1
        vmovupd  %ymm1, 32(%rdx)

        movq    72(%rsp), %rax
        addq    %rax, %rsi              /* A -> next row  */
        movq    64(%rsp), %rax
        addq    %rax, %rdx              /* C -> next row  */
        decq    136(%rsp)
        jnz     .Lw8_rows
        jmp     .Lcol_adv8

        .p2align 4
.Lw8_r4:
        /* 4 rows x 8 columns kernel */
        movq    16(%rsp), %rax          /* nk                     */
        movq    80(%rsp), %r8           /* &A[i+0][0]             */
        leaq    (%r8,%rax,8), %r9       /* &A[i+1][0]             */
        leaq    (%r9,%rax,8), %r10      /* &A[i+2][0]             */
        leaq    (%r10,%rax,8), %r11     /* &A[i+3][0]             */
        movq    96(%rsp), %rdx          /* &B[0][j]               */
        movq    64(%rsp), %rcx          /* cs                     */
        xorl    %esi, %esi              /* k index                */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        .p2align 4
.Lk4x8:
        vbroadcastsd (%r8,%rsi,8), %ymm8
        vbroadcastsd (%r9,%rsi,8), %ymm9
        vbroadcastsd (%r10,%rsi,8), %ymm10
        vbroadcastsd (%r11,%rsi,8), %ymm11
        vmovupd  (%rdx), %ymm12
        vmovupd  32(%rdx), %ymm13

        vmulpd   %ymm12, %ymm8, %ymm14
        vaddpd   %ymm14, %ymm0, %ymm0
        vmulpd   %ymm13, %ymm8, %ymm15
        vaddpd   %ymm15, %ymm4, %ymm4
        vmulpd   %ymm12, %ymm9, %ymm14
        vaddpd   %ymm14, %ymm1, %ymm1
        vmulpd   %ymm13, %ymm9, %ymm15
        vaddpd   %ymm15, %ymm5, %ymm5
        vmulpd   %ymm12, %ymm10, %ymm14
        vaddpd   %ymm14, %ymm2, %ymm2
        vmulpd   %ymm13, %ymm10, %ymm15
        vaddpd   %ymm15, %ymm6, %ymm6
        vmulpd   %ymm12, %ymm11, %ymm14
        vaddpd   %ymm14, %ymm3, %ymm3
        vmulpd   %ymm13, %ymm11, %ymm15
        vaddpd   %ymm15, %ymm7, %ymm7

        addq    %rcx, %rdx
        incq    %rsi
        decq    %rax
        jnz     .Lk4x8

        /* C = alpha * acc + beta * C */
        vbroadcastsd 48(%rsp), %ymm8
        vbroadcastsd 56(%rsp), %ymm9
        vmulpd   %ymm8, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm1, %ymm1
        vmulpd   %ymm8, %ymm2, %ymm2
        vmulpd   %ymm8, %ymm3, %ymm3
        vmulpd   %ymm8, %ymm4, %ymm4
        vmulpd   %ymm8, %ymm5, %ymm5
        vmulpd   %ymm8, %ymm6, %ymm6
        vmulpd   %ymm8, %ymm7, %ymm7

        movq    128(%rsp), %rdx
        /* row 0 */
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)
        vmovupd  32(%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm4, %ymm4
        vmovupd  %ymm4, 32(%rdx)
        addq    %rcx, %rdx
        /* row 1 */
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1
        vmovupd  %ymm1, (%rdx)
        vmovupd  32(%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm5, %ymm5
        vmovupd  %ymm5, 32(%rdx)
        addq    %rcx, %rdx
        /* row 2 */
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        vmovupd  32(%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm6, %ymm6
        vmovupd  %ymm6, 32(%rdx)
        addq    %rcx, %rdx
        /* row 3 */
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm3, %ymm3
        vmovupd  %ymm3, (%rdx)
        vmovupd  32(%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm7, %ymm7
        vmovupd  %ymm7, 32(%rdx)

.Lcol_adv8:
        subq    $8, 112(%rsp)
        addq    $64, 96(%rsp)           /* B_col += 8 columns */
        addq    $64, 128(%rsp)          /* C_cur += 8 columns */
        jmp     .Lcolloop

/* -------------------------- 4 columns ----------------------------- */
.Lcol_w4:
        cmpq    $4, %rax
        jl      .Lscalar

        movq    120(%rsp), %rax
        cmpq    $4, %rax
        je      .Lw4_r4

        /* rn < 4 : one row at a time, 4 columns */
        movq    128(%rsp), %rdx
        movq    80(%rsp), %rsi
        movq    96(%rsp), %r9
        movq    %rax, 136(%rsp)
.Lw4_rows:
        movq    %rsi, %r10
        movq    %r9,  %r11
        movq    64(%rsp), %rcx
        movq    16(%rsp), %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        .p2align 4
.Lk1x4:
        vbroadcastsd (%r10), %ymm8
        vmovupd  (%r11), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        addq    $8, %r10
        addq    %rcx, %r11
        decq    %rax
        jnz     .Lk1x4

        vbroadcastsd 48(%rsp), %ymm8
        vbroadcastsd 56(%rsp), %ymm9
        vmulpd   %ymm8, %ymm0, %ymm0
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)

        movq    72(%rsp), %rax
        addq    %rax, %rsi
        movq    64(%rsp), %rax
        addq    %rax, %rdx
        decq    136(%rsp)
        jnz     .Lw4_rows
        jmp     .Lcol_adv4

        .p2align 4
.Lw4_r4:
        /* 4 rows x 4 columns kernel */
        movq    16(%rsp), %rax
        movq    80(%rsp), %r8
        leaq    (%r8,%rax,8), %r9
        leaq    (%r9,%rax,8), %r10
        leaq    (%r10,%rax,8), %r11
        movq    96(%rsp), %rdx
        movq    64(%rsp), %rcx
        xorl    %esi, %esi
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        .p2align 4
.Lk4x4:
        vbroadcastsd (%r8,%rsi,8), %ymm8
        vbroadcastsd (%r9,%rsi,8), %ymm9
        vbroadcastsd (%r10,%rsi,8), %ymm10
        vbroadcastsd (%r11,%rsi,8), %ymm11
        vmovupd  (%rdx), %ymm12
        vmulpd   %ymm12, %ymm8, %ymm13
        vaddpd   %ymm13, %ymm0, %ymm0
        vmulpd   %ymm12, %ymm9, %ymm13
        vaddpd   %ymm13, %ymm1, %ymm1
        vmulpd   %ymm12, %ymm10, %ymm13
        vaddpd   %ymm13, %ymm2, %ymm2
        vmulpd   %ymm12, %ymm11, %ymm13
        vaddpd   %ymm13, %ymm3, %ymm3
        addq    %rcx, %rdx
        incq    %rsi
        decq    %rax
        jnz     .Lk4x4

        vbroadcastsd 48(%rsp), %ymm8
        vbroadcastsd 56(%rsp), %ymm9
        vmulpd   %ymm8, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm1, %ymm1
        vmulpd   %ymm8, %ymm2, %ymm2
        vmulpd   %ymm8, %ymm3, %ymm3

        movq    128(%rsp), %rdx
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1
        vmovupd  %ymm1, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm3, %ymm3
        vmovupd  %ymm3, (%rdx)

.Lcol_adv4:
        subq    $4, 112(%rsp)
        addq    $32, 96(%rsp)           /* B_col += 4 columns */
        addq    $32, 128(%rsp)          /* C_cur += 4 columns */
        jmp     .Lcolloop

/* ------------- 1..3 remaining columns : scalar tail ---------------- */
.Lscalar:
        movq    80(%rsp), %rax
        movq    %rax, 136(%rsp)         /* A row pointer       */
        movq    128(%rsp), %rax
        movq    %rax, 144(%rsp)         /* C row pointer       */
        movq    120(%rsp), %rax
        movq    %rax, 152(%rsp)         /* row counter = rn    */
        movq    64(%rsp), %rcx          /* cs                  */
.Lsrow:
        movq    112(%rsp), %rax
        movq    %rax, 160(%rsp)         /* column counter      */
        movq    96(%rsp), %r10          /* &B[0][j]            */
.Lscol:
        movq    136(%rsp), %rax         /* &A[i][0]            */
        movq    %r10, %r11              /* &B[0][j]            */
        movq    16(%rsp), %rsi          /* k counter = nk      */
        vxorpd  %xmm0, %xmm0, %xmm0
.Lsdp:
        movsd   (%rax), %xmm1
        mulsd   (%r11), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rax
        addq    %rcx, %r11
        decq    %rsi
        jnz     .Lsdp

        movq    144(%rsp), %rax
        movsd   (%rax), %xmm1
        mulsd   56(%rsp), %xmm1         /* beta  * C           */
        movsd   48(%rsp), %xmm2         /* alpha * sum         */
        mulsd   %xmm2, %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rax)

        addq    $8, %r10                /* next column of B    */
        addq    $8, 144(%rsp)           /* next C element      */
        decq    160(%rsp)
        jnz     .Lscol

        movq    72(%rsp), %rax
        addq    %rax, 136(%rsp)         /* next row of A       */
        movq    64(%rsp), %rax
        addq    %rax, 144(%rsp)         /* next row of C       */
        decq    152(%rsp)
        jnz     .Lsrow

/* ================== advance to the next row block =================== */
.Lrownext:
        movq    120(%rsp), %rax         /* rn                  */
        subq    %rax, 104(%rsp)         /* rows_rem -= rn      */
        movq    72(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * as             */
        addq    %rdx, 80(%rsp)          /* A_block += ...      */
        movq    64(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * cs             */
        addq    %rdx, 88(%rsp)          /* C_block += ...      */
        jmp     .Lrowloop

.Ldone:
        addq    $256, %rsp
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
