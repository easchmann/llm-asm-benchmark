/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes:
 *     y[0..n-1] = 0
 *     for i in 0..m-1:
 *         tmp[i] = sum_j A[i*n+j] * x[j]
 *         for j in 0..n-1:
 *             y[j] += A[i*n+j] * tmp[i]
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
 * Arguments: m = %rdi, n = %rsi, A = %rdx, x = %rcx, y = %r8, tmp = %r9.
 * Uses 256-bit AVX instructions (no AVX-512, no FMA, no calls).
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function

atax:
        push    %rbx

        /* Registers kept across the row loop:
         *   %rdi = rows remaining,  %rsi = n,  %rbx = &A[i][0],
         *   %rcx = x,  %r8 = y,  %r9 = &tmp[i],  %r11 = row stride in bytes
         */
        movq    %rdx, %rbx              /* %rbx = A */

        /* ------------------------- zero y[0 .. n-1] ------------------ */
        vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0 */
        movq    %r8,  %rax              /* running pointer into y */
        movq    %rsi, %rdx
        shrq    $2,   %rdx              /* number of full 4-double blocks */
        jz      .Lzero_scalar
.Lzero_vec:
        vmovupd %ymm0, (%rax)
        addq    $32,  %rax
        decq    %rdx
        jnz     .Lzero_vec
.Lzero_scalar:
        movq    %rsi, %rdx
        andq    $3,   %rdx              /* n % 4 */
        jz      .Lzero_done
.Lzero_tail:
        vmovsd  %xmm0, (%rax)
        addq    $8,   %rax
        decq    %rdx
        jnz     .Lzero_tail
.Lzero_done:

        movq    %rsi, %r11
        shlq    $3,   %r11              /* %r11 = n * 8 (row stride) */

        /* =========================== row loop ======================== */
.Lrow:
        /* ---- tmp[i] = sum_j A[i][j] * x[j] ----
         * The vector accumulator keeps one partial sum per lane:
         * lane l sums the terms with j == l (mod 4).  All four lane
         * sums must be added horizontally before storing tmp[i].
         */
        vpxor   %xmm3, %xmm3, %xmm3     /* accumulator = 0 (all lanes) */
        xorl    %r10d, %r10d            /* j = 0 */
        movq    %rsi, %rdx
        andq    $-4,  %rdx              /* limit of the 4-wide part */
.Ldot_vec:
        cmpq    %rdx, %r10
        jae     .Ldot_scalar
        vmovupd (%rbx,%r10,8), %ymm1    /* A[i][j .. j+3] */
        vmovupd (%rcx,%r10,8), %ymm2    /* x[j .. j+3] */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3     /* acc += A*x (per lane) */
        addq    $4,   %r10
        jmp     .Ldot_vec
.Ldot_scalar:
        cmpq    %rsi, %r10
        jae     .Ldot_reduce
.Ldot_scal:                             /* scalar tail, adds into lane 0 */
        vmovsd  (%rbx,%r10,8), %xmm1    /* A[i][j] */
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ldot_scal
.Ldot_reduce:                           /* horizontal sum of all 4 lanes */
        vextractf128 $1, %ymm3, %xmm1   /* xmm1 = [v2, v3] */
        vaddpd  %xmm1, %xmm3, %xmm3     /* xmm3 = [v0+t + v2, v1 + v3] */
        vpermilpd $1, %xmm3, %xmm1      /* xmm1 = [v1+v3, v0+t+v2] */
        vaddsd  %xmm1, %xmm3, %xmm3     /* lane 0 = total sum */
.Ldot_store:
        vmovsd  %xmm3, (%r9)            /* tmp[i] = full dot product */
        vbroadcastsd (%r9), %ymm4       /* ymm4 = tmp[i] in all lanes */

        /* ---- y[j] += A[i][j] * tmp[i] ---- */
        xorl    %r10d, %r10d            /* j = 0 */
        movq    %rsi, %rdx
        andq    $-4,  %rdx
.Lay_vec:
        cmpq    %rdx, %r10
        jae     .Lay_scalar
        vmovupd (%rbx,%r10,8), %ymm1    /* A[i][j .. j+3] */
        vmulpd  %ymm4, %ymm1, %ymm1     /* A * tmp[i] */
        vmovupd (%r8,%r10,8),  %ymm2    /* y[j .. j+3] */
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r10,8)
        addq    $4,   %r10
        jmp     .Lay_vec
.Lay_scalar:
        cmpq    %rsi, %r10
        jae     .Lay_next
.Lay_scal:
        vmovsd  (%rbx,%r10,8), %xmm1    /* A[i][j] */
        vmulsd  %xmm4, %xmm1, %xmm1     /* * tmp[i] (low lane of %ymm4) */
        vmovsd  (%r8,%r10,8),  %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r10,8)
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lay_scal
.Lay_next:
        addq    %r11, %rbx              /* advance to next row of A */
        addq    $8,   %r9               /* next tmp slot */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        pop     %rbx
        ret

        .size   atax, .-atax
