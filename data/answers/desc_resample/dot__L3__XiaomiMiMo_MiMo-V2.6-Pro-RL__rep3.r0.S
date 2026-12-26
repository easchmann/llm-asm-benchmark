/*
 *  double dot(long n, const double *x, const double *y)
 *
 *  System V AMD64:  rdi = n, rsi = x, rdx = y, result in xmm0 (low lane).
 *
 *  Vectorized with 256-bit AVX (unaligned loads, no AVX-512, no external calls).
 *
 *  - main loop : 16 elements (4 YMM chunks) with 4 independent accumulators
 *  - tail      : 4 elements at a time, then a scalar double tail
 *  - final     : horizontal reduction into the low lane of xmm0
 */

        .text
        .globl  dot
        .type   dot, @function

dot:
        # --- zero the accumulators -------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0          # acc0 (4 doubles)
        vxorpd  %ymm1, %ymm1, %ymm1          # acc1
        vxorpd  %ymm2, %ymm2, %ymm2          # acc2
        vxorpd  %ymm3, %ymm3, %ymm3          # acc3
        vxorpd  %ymm12, %ymm12, %ymm12       # scalar tail accumulator (lane 0)

        movq    %rdi, %rcx                   # rcx = n
        cmpq    $16, %rcx
        jl      .Ltail                       # n < 16 -> skip big loop

        movq    %rcx, %rax
        shrq    $4, %rax                     # rax = n / 16

        .p2align 4
.Lloop16:
        vmovupd   0(%rsi), %ymm8
        vmulpd    0(%rdx), %ymm8, %ymm8
        vaddpd    %ymm8, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm9
        vmulpd   32(%rdx), %ymm9, %ymm9
        vaddpd   %ymm9, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm10
        vmulpd   64(%rdx), %ymm10, %ymm10
        vaddpd   %ymm10, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm11
        vmulpd   96(%rdx), %ymm11, %ymm11
        vaddpd   %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jnz     .Lloop16

        andq    $15, %rcx                    # remaining elements

        # --- tail: up to 15 elements -----------------------------------
.Ltail:
        cmpq    $4, %rcx
        jl      .Lscalar

.Lloop4:
        vmovupd (%rsi), %ymm8
        vmulpd  (%rdx), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lloop4

.Lscalar:
        testq   %rcx, %rcx
        jz      .Lreduce

.Lloop1:
        vmovsd  (%rsi), %xmm13
        vmulsd  (%rdx), %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop1

        # --- horizontal reduction ---------------------------------------
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0          # 4 partial sums in ymm0

        vextractf128 $1, %ymm0, %xmm1        # high half
        vaddpd  %xmm1, %xmm0, %xmm0          # [a0+a2, a1+a3]
        vunpckhpd %xmm0, %xmm0, %xmm2        # xmm2[0] = old xmm0[1]
        vaddsd  %xmm2, %xmm0, %xmm0          # scalar sum of the vector part
        vaddsd  %xmm12, %xmm0, %xmm0         # add residual scalar products

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
