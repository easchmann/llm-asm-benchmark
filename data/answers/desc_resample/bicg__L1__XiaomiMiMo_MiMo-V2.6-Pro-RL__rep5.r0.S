/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A : n x m matrix, row-major  ->  A[i][j] == A[i*m + j]
 * s, p : m doubles  (s is output only)
 * q, r : n doubles  (q is output only)
 *
 *     for j = 0 .. m-1 :  s[j] = 0
 *     for i = 0 .. n-1
 *         q[i] = sum_j A[i][j] * p[j]
 *         for j = 0 .. m-1
 *             s[j] = s[j] + r[i] * A[i][j]
 *
 * System V AMD64 ABI:
 *     rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p   8(%rsp) = r
 *
 * SIMD: SSE2/AVX/AVX2 (256-bit FP + vbroadcastsd).  No AVX-512, no calls.
 *
 * Register map inside the row loop
 *     r15 = m        rbx = rows left      r12 = &r[i]
 *     r13 = p base   r14 = s base         r8  = &q[i]
 *     rdx = A row cursor   rcx = p cursor   rdi = m   rax = counter
 *     ymm0..7  data
 *     ymm8..11 q partial sums    ymm12,13 scratch
 *     ymm15 = broadcast of r[i]  xmm14 = scalar tail sum for q[i]
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %r12          /* r */
        movq    %rdi, %r15              /* m */
        movq    %rsi, %rbx              /* n */
        movq    %rcx, %r14              /* s */
        movq    %r9,  %r13              /* p */
        /* rdx = A (row pointer), r8 = q (row pointer) */

        /* ---- zero s[0 .. m-1] ---- */
        movq    %r14, %rdi
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r15, %rax
        movq    %rax, %rcx
        shrq    $2, %rcx                /* m/4 chunks of 4 doubles */
        jz      .Lzs_tail
        .p2align 4
.Lzs_loop:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lzs_loop
.Lzs_tail:
        movq    %rax, %rcx
        andq    $3, %rcx
        jz      .Lzs_done
.Lzs_tail_loop:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzs_tail_loop
.Lzs_done:

        testq   %rbx, %rbx
        jle     .Ldone

        /* ================= row loop ================= */
        .p2align 4
.Lrow:
        vbroadcastsd (%r12), %ymm15     /* r[i] */
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %xmm14, %xmm14, %xmm14

        movq    %r13, %rcx              /* p cursor */
        movq    %r14, %rdx              /* s cursor */
        movq    %r15, %rdi              /* m        */
        movq    %rdi, %rax
        shrq    $4, %rax                /* groups of 16 doubles */
        jz      .Lrest8

        /* ---- main loop: 16 doubles, 4 accumulators ---- */
        .p2align 4
.Lmain16:
        vmovupd  (%rsi), %ymm0
        vmovupd  (%rcx), %ymm4
        vmulpd   %ymm4, %ymm0, %ymm12
        vaddpd   %ymm12, %ymm8, %ymm8

        vmovupd  32(%rsi), %ymm1
        vmovupd  32(%rcx), %ymm5
        vmulpd   %ymm5, %ymm1, %ymm13
        vaddpd   %ymm13, %ymm9, %ymm9

        vmulpd   %ymm15, %ymm0, %ymm12
        vaddpd   (%rdx), %ymm12, %ymm12
        vmovupd  %ymm12, (%rdx)

        vmulpd   %ymm15, %ymm1, %ymm13
        vaddpd   32(%rdx), %ymm13, %ymm13
        vmovupd  %ymm13, 32(%rdx)

        vmovupd  64(%rsi), %ymm2
        vmovupd  64(%rcx), %ymm6
        vmulpd   %ymm6, %ymm2, %ymm12
        vaddpd   %ymm12, %ymm10, %ymm10

        vmovupd  96(%rsi), %ymm3
        vmovupd  96(%rcx), %ymm7
        vmulpd   %ymm7, %ymm3, %ymm13
        vaddpd   %ymm13, %ymm11, %ymm11

        vmulpd   %ymm15, %ymm2, %ymm12
        vaddpd   64(%rdx), %ymm12, %ymm12
        vmovupd  %ymm12, 64(%rdx)

        vmulpd   %ymm15, %ymm3, %ymm13
        vaddpd   96(%rdx), %ymm13, %ymm13
        vmovupd  %ymm13, 96(%rdx)

        addq     $128, %rsi
        addq     $128, %rcx
        addq     $128, %rdx
        decq     %rax
        jnz      .Lmain16

        /* ---- leftover group of 8 doubles ---- */
.Lrest8:
        testq   $8, %rdi
        jz      .Lrest4
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmovupd (%rcx), %ymm3
        vmovupd 32(%rcx), %ymm4
        vmulpd  %ymm3, %ymm0, %ymm12
        vmulpd  %ymm4, %ymm1, %ymm13
        vaddpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm13, %ymm9, %ymm9
        vmulpd  %ymm15, %ymm0, %ymm12
        vaddpd  (%rdx), %ymm12, %ymm12
        vmovupd %ymm12, (%rdx)
        vmulpd  %ymm15, %ymm1, %ymm13
        vaddpd  32(%rdx), %ymm13, %ymm13
        vmovupd %ymm13, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rcx
        addq    $64, %rdx

        /* ---- leftover group of 4 doubles ---- */
.Lrest4:
        testq   $4, %rdi
        jz      .Lrest3
        vmovupd (%rsi), %ymm0
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm3, %ymm0, %ymm12
        vaddpd  %ymm12, %ymm8, %ymm8
        vmulpd  %ymm15, %ymm0, %ymm12
        vaddpd  (%rdx), %ymm12, %ymm12
        vmovupd %ymm12, (%rdx)
        addq    $32, %rsi
        addq    $32, %rcx
        addq    $32, %rdx

        /* ---- scalar tail (m & 3) ---- */
.Lrest3:
        movq    %rdi, %rax
        andq    $3, %rax
        jz      .Lqsum
.Lscalar:
        vmovsd  (%rsi), %xmm5
        vmovsd  (%rcx), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm14, %xmm14
        vmulsd  %xmm15, %xmm5, %xmm6
        vaddsd  (%rdx), %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx)
        addq    $8, %rsi
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rax
        jnz     .Lscalar

        /* ---- horizontal sum -> q[i] ---- */
.Lqsum:
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm12
        vaddpd  %xmm8, %xmm12, %xmm12
        vpermilpd $1, %xmm12, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm14, %xmm12, %xmm12
        vmovsd  %xmm12, (%r8)

        /* ---- next row ---- */
        addq    $8, %r8
        addq    $8, %r12
        decq    %rbx
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
