/*
 * atax: y = A^T (A x)   —  x86-64, System V ABI, GNU assembler (AT&T syntax)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * A is m x n, row-major: A(i,j) = A[i*n + j].  x, y have n elements,
 * tmp has m elements (used as scratch for A*x).  No arrays overlap.
 * m, n >= 1.
 *
 * Pass 1 : tmp[i] = sum_j A[i][j] * x[j]                     (unit stride)
 * Zero   : y[j] = 0.0
 * Pass 2 : y[j] += A[i][j] * tmp[i]  for all rows i          (unit stride)
 *
 * Register use (System V):
 *   rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
 *   rbx=A  r12=n  r13=m  r14=tmp  r15=x (pass 1) / y (pass 2)
 *   y keeps living in r8 until pass 2 (never clobbered before that).
 *
 * Vectorisation: AVX 256-bit (4 doubles), 16-wide unrolled inner loops with
 * 4 independent accumulators / read-modify-write groups, then 4-wide loops,
 * then exact scalar tails (always limited to the remaining n mod 4 elements,
 * so nothing is ever read or written outside the arrays).  No FMA, no AVX-512,
 * no calls.
 *
 * A scalar-tail accumulator uses xmm13 (NOT xmm2, which is the low lane of
 * the second 4-lane accumulator ymm2 — using xmm2 there would corrupt it).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbx          /* A   */
        movq    %rsi, %r12          /* n   */
        movq    %rdi, %r13          /* m   */
        movq    %r9,  %r14          /* tmp */
        movq    %rcx, %r15          /* x   (y stays in r8) */

/* ------------------------------------------------------------------ *
 *  Pass 1 :  tmp = A * x
 * ------------------------------------------------------------------ */
        movq    %r13, %rsi          /* row countdown */
        movq    %rbx, %rax          /* A row cursor  */
        movq    %r14, %r11          /* tmp write cursor */

.Lrow1:
        movq    %rax, %rdi          /* A row cursor  */
        movq    %r15, %rcx          /* x base        */
        movq    %r12, %rdx          /* k = n         */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm13, %ymm13, %ymm13   /* scalar tail accumulator */

        /* 16-wide unrolled dot product */
        movq    %rdx, %r9
        shrq    $4, %r9
        je      .L1_4
.L1_16:
        vmovupd  0(%rdi), %ymm4
        vmovupd 32(%rdi), %ymm6
        vmovupd 64(%rdi), %ymm8
        vmovupd 96(%rdi), %ymm10
        vmovupd  0(%rcx), %ymm5
        vmovupd 32(%rcx), %ymm7
        vmovupd 64(%rcx), %ymm9
        vmovupd 96(%rcx), %ymm11

        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3

        addq    $128, %rdi
        addq    $128, %rcx
        decq    %r9
        jne     .L1_16

.L1_4:
        /* 4-wide dot product over the next 12 elements at most */
        andq    $15, %rdx
        movq    %rdx, %r9
        shrq    $2, %r9
        je      .L1_sc
.L1_4l:
        vmovupd (%rdi), %ymm4
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %rcx
        decq    %r9
        jne     .L1_4l

.L1_sc:
        /* scalar tail: exactly (n mod 4) elements */
        andq    $3, %rdx
        je      .L1_red
.L1_scl:
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm13, %xmm13
        addq    $8, %rdi
        addq    $8, %rcx
        decq    %rdx
        jne     .L1_scl

.L1_red:
        /* horizontal reduction of ymm0..ymm3 + xmm13 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0

        vmovsd  %xmm0, (%r11)       /* tmp[i] */
        addq    $8, %r11

        leaq    (%rax,%r12,8), %rax /* next A row (stride 8*n) */
        decq    %rsi
        jne     .Lrow1

/* ------------------------------------------------------------------ *
 *  Initialisation : y = 0  (y is output-only, contents undefined)
 * ------------------------------------------------------------------ */
        movq    %r8, %r15           /* y base */
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    %r12, %rdx          /* k = n   */
        xorq    %rax, %rax          /* byte offset into y */

        movq    %rdx, %r9
        shrq    $2, %r9
        je      .Lz_sc
.Lz_vec:
        vmovupd %ymm5, (%r15,%rax)
        addq    $32, %rax
        decq    %r9
        jne     .Lz_vec

.Lz_sc:
        andq    $3, %rdx            /* exactly n mod 4 stores */
        je      .Lp2
.Lz_scl:
        vmovsd  %xmm5, (%r15,%rax)
        addq    $8, %rax
        decq    %rdx
        jne     .Lz_scl

/* ------------------------------------------------------------------ *
 *  Pass 2 :  y += A^T * tmp     (done row-wise: y[j] += A[i][j] * tmp[i])
 * ------------------------------------------------------------------ */
.Lp2:
        movq    %rbx, %rax          /* A row cursor   */
        movq    %r14, %r10          /* tmp read cursor */
        movq    %r13, %rsi          /* row countdown  */

.Lrow2:
        vbroadcastsd (%r10), %ymm12 /* t = tmp[i] */
        addq    $8, %r10

        movq    %rax, %rdi          /* A row cursor */
        movq    %r15, %rcx          /* y base       */
        movq    %r12, %rdx          /* k = n        */

        /* 16-wide, 4 chunks of 4 */
        movq    %rdx, %r9
        shrq    $4, %r9
        je      .L2_4
.L2_16:
        vmovupd  0(%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd 64(%rdi), %ymm6
        vmovupd 96(%rdi), %ymm7

        vmovupd  0(%rcx), %ymm0
        vmovupd 32(%rcx), %ymm1
        vmovupd 64(%rcx), %ymm2
        vmovupd 96(%rcx), %ymm3

        vmulpd  %ymm12, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmulpd  %ymm12, %ymm5, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmulpd  %ymm12, %ymm6, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm12, %ymm7, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        vmovupd %ymm0,  0(%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $128, %rdi
        addq    $128, %rcx
        decq    %r9
        jne     .L2_16

.L2_4:
        /* 4-wide read-modify-write */
        andq    $15, %rdx
        movq    %rdx, %r9
        shrq    $2, %r9
        je      .L2_sc
.L2_4l:
        vmovupd (%rdi), %ymm4
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm12, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rdi
        addq    $32, %rcx
        decq    %r9
        jne     .L2_4l

.L2_sc:
        /* scalar tail: exactly (n mod 4) elements */
        andq    $3, %rdx
        je      .L2_end
.L2_scl:
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm12, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rdi
        addq    $8, %rcx
        decq    %rdx
        jne     .L2_scl

.L2_end:
        leaq    (%rax,%r12,8), %rax /* next A row (stride 8*n) */
        decq    %rsi
        jne     .Lrow2

/* ------------------------------------------------------------------ */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax

        .section        .note.GNU-stack,"",@progbits
