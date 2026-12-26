/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V (Linux), GNU assembler, AT&T syntax.
 *
 * A and B are n x n double matrices in row-major order (element (i,j) at
 * i*n + j).  For each of the `tsteps` time steps:
 *
 *   pass 1:  B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
 *                           + A[i+1][j] + A[i-1][j])
 *   pass 2:  A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1]
 *                           + B[i+1][j] + B[i-1][j])
 *
 * for all interior points 1 <= i,j <= n-2; border rows/columns of both
 * matrices are never written.  Each pass reads only one matrix and writes
 * only the other, so no temporary storage is needed and there is no
 * in-place hazard.
 *
 * Kernel: AVX 256-bit (4 doubles per vector), unaligned loads/stores (the
 * interior starts at column 1, so 32-byte alignment cannot be assumed).
 * The accumulation per element follows the C expression order exactly
 * (((cur+left)+right)+down)+up, then *= 0.2; no FMA, no reciprocal
 * approximation.  Every lane computes one element independently, so the
 * vector results match a scalar evaluation bit for bit (subject only to the
 * same rounding as the scalar code).
 *
 * Loop structure per sweep:
 *   rows i = 1 .. n-2
 *      wide   : 8 columns per iteration (two YMM groups)
 *      medium : 4 columns per iteration (one YMM group)
 *      scalar : 1 column per iteration (1..3 leftovers)
 *
 * Pointer stepping:
 *   While processing a row, the four source/destination pointers advance
 *   8 bytes per column processed.  After the interior width w = n-2 columns
 *   have been done, every pointer sits at column n-1 of its row, so reaching
 *   column 1 of the *next* row costs exactly
 *
 *        stride - 8*w = 8n - 8(n-2) = 16 bytes
 *
 *   (this is %r13; it is NOT a full row stride -- advancing by the stride
 *   here would leave the pointers at column n-1 of the next row, which is
 *   incorrect and would eventually store outside the arrays).
 *
 * Register usage:
 *   rbx = A, rbp = B, r12 = remaining tsteps,
 *   r14 = row stride in bytes (8*n), r15 = interior width w = n-2,
 *   r13 = inter-row pointer step (stride - 8*w = 16 bytes)
 *   r8/r9 = src/dst base of the current pass
 *   r10 = rows remaining, rsi = columns remaining
 *   r11 = p_mid (src row i,   col j), rax = p_up (row i-1),
 *   rcx = p_dn (src row i+1), rdx = p_out (dst row i, col j)
 *   ymm5 = broadcast double 0.2 (xmm5 low lane used by the scalar tail)
 */

        .macro  SWEEP src, dst, tag
        movq    \src, %r8               /* source matrix base        */
        movq    \dst, %r9               /* destination matrix base   */

        movq    %r15, %r10              /* rows to process: n-2      */
        testq   %r10, %r10
        jle     .Lsw_done\tag           /* n <= 2 => no interior     */

        leaq    8(%r8), %r11
        addq    %r14, %r11              /* p_mid = src + 1*stride + 8 */
        leaq    (%r11,%r14), %rcx       /* p_dn  = p_mid + stride    */
        movq    %r11, %rax
        subq    %r14, %rax              /* p_up  = p_mid - stride    */
        leaq    8(%r9), %rdx
        addq    %r14, %rdx              /* p_out = dst + 1*stride + 8 */

        /* ---------------- row loop: i = 1 .. n-2 ---------------- */
.Lsw_row\tag:
        movq    %r15, %rsi              /* columns left: n-2         */

        /* ---- wide loop: 8 columns (two YMM groups) per pass ---- */
.Lsw_wide\tag:
        cmpq    $8, %rsi
        jl      .Lsw_med\tag

        /* group A: columns j .. j+3 */
        vmovupd (%r11), %ymm0           /* cur   = src(i,j)          */
        vmovupd -8(%r11), %ymm1         /* left  = src(i,j-1)        */
        vmovupd 8(%r11), %ymm2          /* right = src(i,j+1)        */
        vmovupd (%rcx), %ymm3           /* down  = src(i+1,j)        */
        vmovupd (%rax), %ymm4           /* up    = src(i-1,j)        */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)           /* dst(i, j .. j+3)          */

        /* group B: columns j+4 .. j+7 */
        vmovupd 32(%r11), %ymm6
        vmovupd 24(%r11), %ymm7
        vmovupd 40(%r11), %ymm8
        vmovupd 32(%rcx), %ymm9
        vmovupd 32(%rax), %ymm10
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm8, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm6, %ymm6
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdx)         /* dst(i, j+4 .. j+7)        */

        addq    $64, %r11
        addq    $64, %rax
        addq    $64, %rcx
        addq    $64, %rdx
        subq    $8, %rsi
        jmp     .Lsw_wide\tag

        /* ------------ medium loop: 4 columns ------------ */
.Lsw_med\tag:
        cmpq    $4, %rsi
        jl      .Lsw_scalar\tag

        vmovupd (%r11), %ymm0
        vmovupd -8(%r11), %ymm1
        vmovupd 8(%r11), %ymm2
        vmovupd (%rcx), %ymm3
        vmovupd (%rax), %ymm4
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)

        addq    $32, %r11
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        subq    $4, %rsi
        jmp     .Lsw_med\tag

        /* ------------ scalar tail: 0..3 columns ------------ */
.Lsw_scalar\tag:
        testq   %rsi, %rsi
        jle     .Lsw_next\tag

.Lsw_sloop\tag:
        vmovsd  (%r11), %xmm0           /* cur                       */
        vmovsd  -8(%r11), %xmm1         /* left                      */
        vmovsd  8(%r11), %xmm2          /* right                     */
        vmovsd  (%rcx), %xmm3           /* down  = row i+1           */
        vmovsd  (%rax), %xmm4           /* up    = row i-1           */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0     /* low lane of ymm5 = 0.2    */
        vmovsd  %xmm0, (%rdx)

        addq    $8, %r11
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rsi
        jnz     .Lsw_sloop\tag

        /* ---------------- next row ---------------- */
        /*
         * The column loops leave the pointers at column n-1 of their rows.
         * Moving to column 1 of the *next* row costs stride - 8*(n-2) = 16
         * bytes (%r13), never a whole row stride.
         */
.Lsw_next\tag:
        addq    %r13, %r11
        addq    %r13, %rax
        addq    %r13, %rcx
        addq    %r13, %rdx
        decq    %r10
        jnz     .Lsw_row\tag

.Lsw_done\tag:
        .endm

/* ------------------------------------------------------------------ */

        .section .rodata
        .p2align 5
.Lc02:
        .quad   0x3FC999999999999A      /* the double 0.2 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                    */
        movq    %rsi, %r13              /* n (temporary)             */
        movq    %rdx, %rbx              /* A                         */
        movq    %rcx, %rbp              /* B                         */

        leaq    (,%rsi,8), %r14         /* row stride in bytes = 8*n */
        leaq    -2(%rsi), %r15          /* interior width w = n-2    */

        /*
         * Inter-row pointer step used after finishing one row's columns:
         *   stride - 8*w = 8*n - 8*(n-2) = 16 bytes.
         */
        movq    %r15, %r13
        shlq    $3, %r13                /* 8*(n-2)                   */
        movq    %r14, %r13
        movq    %r15, %rax
        shlq    $3, %rax                /* 8*(n-2)                   */
        subq    %rax, %r13              /* = 16 bytes                */

        testq   %r12, %r12
        jle     .Ldone                  /* tsteps <= 0: nothing to do */

        vbroadcastsd .Lc02(%rip), %ymm5 /* 0.2 in all 4 lanes        */

        .p2align 4
.Ltime:
        SWEEP   %rbx, %rbp, a           /* A -> B                    */
        SWEEP   %rbp, %rbx, b           /* B -> A                    */

        decq    %r12
        jnz     .Ltime

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
