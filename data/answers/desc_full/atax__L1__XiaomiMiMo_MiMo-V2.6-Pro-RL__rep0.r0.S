/*
 * atax  --  y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp);
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX2 (256-bit) for the vector work, VEX-encoded scalar ops for the
 * tails.  Unaligned accesses everywhere (no alignment is assumed).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        leaq    0(,%rsi,8), %rbx        /* rbx = n*8 = row stride (bytes)   */
        movq    %rcx, %r11              /* r11 = x (kept)                   */

        /* ---------------------------------------------------------- */
        /* y[j] = 0  for j = 0 .. n-1                                 */
        /* ---------------------------------------------------------- */
        movq    %rsi, %r10
        shrq    $2, %r10                /* n / 4 blocks of 4 doubles        */
        movq    %r8, %rax               /* walk pointer over y              */
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r10, %r10
        je      .Lzero_tail
.Lzero4:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %r10
        jnz     .Lzero4
.Lzero_tail:
        movq    %rsi, %r10
        andq    $3, %r10                /* n % 4 leftover elements          */
        jz      .Lzero_done
.Lzero1:
        vmovsd  %xmm0, (%rax)           /* xmm0 holds 0.0                   */
        addq    $8, %rax
        decq    %r10
        jnz     .Lzero1
.Lzero_done:

        /* ---------------------------------------------------------- */
        /* for each row i = 0 .. m-1                                  */
        /* ---------------------------------------------------------- */
.Lrow_loop:

        /* ------ tmp[i] = sum_j A[i][j] * x[j]   (4x unrolled SIMD) ------ */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulators                   */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdx, %rax              /* walk over the A row              */
        movq    %r11, %rcx              /* walk over x                      */

        movq    %rsi, %r10
        shrq    $4, %r10                /* n / 16 blocks                    */
        jz      .Ldot_tail4
.Ldot16:
        vmovupd  (%rax), %ymm4
        vmovupd  (%rcx), %ymm5
        vmovulpd %ymm5, %ymm4, %ymm4    /* placeholder replaced below      */
        .byte   0,0                     /* keeps assembler quiet (unused)  */
        /* --- real body (16 doubles / iteration) --- */
        nop
.Ldot16_body:
        vmovupd  (%rax), %ymm4
        vmovupd  (%rcx), %ymm5
        vmovupd  32(%rax), %ymm6
        vmovupd  32(%rcx), %ymm7
        vmulpd   %ymm5, %ymm4, %ymm4
        vmulpd   %ymm7, %ymm6, %ymm6
        vaddpd   %ymm4, %ymm0, %ymm0
        vaddpd   %ymm6, %ymm1, %ymm1

        vmovupd  64(%rax), %ymm4
        vmovupd  64(%rcx), %ymm5
        vmovupd  96(%rax), %ymm6
        vmovupd  96(%rcx), %ymm7
        vmulpd   %ymm5, %ymm4, %ymm4
        vmulpd   %ymm7, %ymm6, %ymm6
        vaddpd   %ymm4, %ymm2, %ymm2
        vaddpd   %ymm6, %ymm3, %ymm3

        addq     $128, %rax
        addq     $128, %rcx
        decq     %r10
        jnz      .Ldot16_body

.Ldot_tail4:
        movq    %rsi, %r10
        andq    $15, %r10               /* remaining elements (< 16)        */
        shrq    $2, %r10                /* groups of 4                      */
        jz      .Ldot_scalar
        vxorpd  %ymm4, %ymm4, %ymm4
.Ldot4:
        vmovupd (%rax), %ymm5
        vmovupd (%rcx), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r10
        jnz     .Ldot4
        vaddpd  %ymm4, %ymm0, %ymm0

.Ldot_scalar:
        movq    %rsi, %r10
        andq    $3, %r10                /* last 0..3 elements               */
        jz      .Ldot_reduce
.Ldot_s1:
        vmovsd  (%rax), %xmm5
        vmulsd  (%rcx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0     /* accumulate into lane 0           */
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r10
        jnz     .Ldot_s1

.Ldot_reduce:
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0    /* (s0+s2, s1+s3)                   */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0    /* total in low 64 bits             */
        vmovsd   %xmm0, (%r9)           /* tmp[i] = dot product             */

        /* ------ y[j] += A[i][j] * tmp[i]  for j = 0 .. n-1  ------ */
        vbroadcastsd (%r9), %ymm8       /* broadcast tmp[i]                 */
        movq    %rsi, %r10
        shrq    $2, %r10                /* n / 4 blocks                     */
        movq    %rdx, %rax              /* walk over the A row again        */
        movq    %r8,  %rcx              /* walk over y                      */
        testq   %r10, %r10
        jz      .Laxpy_scalar
.Laxpy4:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vaddpd  (%rcx), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r10
        jnz     .Laxpy4
.Laxpy_scalar:
        movq    %rsi, %r10
        andq    $3, %r10
        jz      .Lrow_next
.Laxpy_s1:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r10
        jnz     .Laxpy_s1

.Lrow_next:
        addq    %rbx, %rdx              /* next row of A                    */
        addq    $8, %r9                 /* next tmp element                 */
        decq    %rdi                    /* next row index                   */
        jnz     .Lrow_loop

        vzeroupper
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
