/*
 * atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * tmp[i] = sum_j A[i*n + j] * x[j]                     (i = 0 .. m-1)
 * y[j]   = sum_i A[i*n + j] * tmp[i]                   (j = 0 .. n-1)
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * Uses SSE2 / AVX / AVX2 only (no AVX-512, no FMA), makes no calls.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* persistent values */
        movq    %rdi, %r13              /* r13 = m                */
        movq    %rsi, %r12              /* r12 = n                */
        movq    %rdx, %rbx              /* rbx = A                */
        movq    %r8,  %r15              /* r15 = y                */
        movq    %r9,  %r14              /* r14 = tmp              */
        leaq    0(,%r12,8), %rbp        /* rbp = row stride = 8n  */

        movq    %r12, %rsi              /* rsi = n / 4 (4-wide blocks) */
        shrq    $2, %rsi
        movq    %r12, %rdx              /* rdx = n & 3 (tail flags)    */
        andq    $3, %rdx
        /* rcx still holds x */

        /* ============================================================
         * Pass 1:  tmp = A * x
         * rdi  = pointer into current row of A (advances across rows)
         * r10  = pointer into x (reset each row)
         * r11  = pointer into tmp (write)
         * r8   = rows remaining
         * rax  = inner counter
         * ============================================================ */
        movq    %r13, %r8               /* row counter */
        movq    %rbx, %rdi              /* A row pointer */
        movq    %r14, %r11              /* tmp write pointer */

.Lrow1:
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-wide accumulator  */
        vxorpd  %xmm3, %xmm3, %xmm3     /* 2-wide accumulator  */
        vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator  */
        movq    %rcx, %r10              /* x pointer           */
        movq    %rsi, %rax              /* n/4 iterations      */

        testq   %rax, %rax
        jz      .Lno_vec1
.Lvec1:
        vmovupd (%rdi), %ymm1
        vmovupd (%r10), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %r10
        decq    %rax
        jnz     .Lvec1
.Lno_vec1:

        /* 2-element tail (128-bit, SSE2 doubles) */
        testb   $2, %dl
        jz      .Lno_2_1
        vmovupd (%rdi), %xmm1
        vmovupd (%r10), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm3, %xmm3
        addq    $16, %rdi
        addq    $16, %r10
.Lno_2_1:

        /* 1-element tail */
        testb   $1, %dl
        jz      .Lno_1_1
        vmovsd  (%rdi), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        addq    $8, %rdi
        addq    $8, %r10
.Lno_1_1:

        /* horizontal reduction into a single double */
        vextractf128 $1, %ymm0, %xmm1   /* high 128 bits                */
        vaddpd  %xmm1, %xmm0, %xmm0     /* 4 lanes -> 2 lanes           */
        vaddpd  %xmm3, %xmm0, %xmm0     /* add 2-wide tail              */
        vpermilpd $1, %xmm0, %xmm1      /* swap the two doubles         */
        vaddsd  %xmm1, %xmm0, %xmm0     /* 2 lanes -> 1 lane            */
        vaddsd  %xmm4, %xmm0, %xmm0     /* add scalar tail              */
        vmovsd  %xmm0, (%r11)           /* store tmp[i]                 */
        addq    $8, %r11

        decq    %r8
        jnz     .Lrow1

        /* ============================================================
         * Pass 2:  y = A^T * tmp
         * rdi = column byte offset within a row (== offset in y)
         * r10 = pointer at the block's columns of current row
         * r11 = pointer into tmp (read)
         * r8  = 4-column blocks remaining, rax = rows remaining
         * ============================================================ */
        xorq    %rdi, %rdi
        movq    %rsi, %r8               /* number of 4-column blocks */
        testq   %r8, %r8
        jz      .Lno_blocks

.Lblock4:
        vxorpd  %ymm0, %ymm0, %ymm0     /* y[j0..j0+3] accumulators */
        leaq    (%rbx,%rdi), %r10       /* &A[0][j0]                */
        movq    %r14, %r11              /* &tmp[0]                  */
        movq    %r13, %rax              /* m rows                   */

.Lin4:
        vmovupd (%r10), %ymm1           /* A[i][j0..j0+3]           */
        vbroadcastsd (%r11), %ymm2      /* tmp[i] in all 4 lanes    */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %rbp, %r10              /* next row                 */
        addq    $8, %r11
        decq    %rax
        jnz     .Lin4

        vmovupd %ymm0, (%r15,%rdi)      /* y[j0..j0+3]              */
        addq    $32, %rdi
        decq    %r8
        jnz     .Lblock4

.Lno_blocks:
        /* 2-column tail block */
        testb   $2, %dl
        jz      .Lno_2_2

        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%rbx,%rdi), %r10
        movq    %r14, %r11
        movq    %r13, %rax

.Lin2:
        vmovupd (%r10), %xmm1           /* two column values        */
        vmovsd  (%r11), %xmm2
        vunpcklpd %xmm2, %xmm2, %xmm2   /* duplicate tmp[i]         */
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        addq    %rbp, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lin2

        vmovupd %xmm0, (%r15,%rdi)
        addq    $16, %rdi

.Lno_2_2:
        /* last column */
        testb   $1, %dl
        jz      .Lno_1_2

        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%rbx,%rdi), %r10
        movq    %r14, %r11
        movq    %r13, %rax

.Lin1:
        vmovsd  (%r10), %xmm1
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbp, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lin1

        vmovsd  %xmm0, (%r15,%rdi)

.Lno_1_2:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
