/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64:  n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * GNU as, AT&T syntax, AVX (no AVX-512), no external calls.
 *
 * BUG FIXED with respect to the previous version:
 *   A VEX.128 instruction that writes an XMM register ZEROES the upper 128
 *   bits of the matching YMM register.  Folding in the 2- and 1-element
 *   tails with `vaddpd/vaddsd %xmm.., %xmm0, %xmm0` therefore destroyed the
 *   upper lanes of the 256-bit accumulator, losing most of the sum.
 *   In this version every accumulator update is a full-width 256-bit add
 *   (tail pieces live in a register whose upper lanes are genuinely zero),
 *   and the narrowing to one double is done only at the very end.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        # four 256-bit accumulators (4 doubles each = 16 lanes total)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx              # rcx = elements left to consume

        # ---------------- main loop: 16 doubles per iteration ----------------
        cmpq    $16, %rcx
        jb      .Llt16

        .p2align 4
.Lloop16:
        vmovupd (%rsi),           %ymm4
        vmovupd 32(%rsi),         %ymm5
        vmovupd 64(%rsi),         %ymm6
        vmovupd 96(%rsi),         %ymm7
        vmulpd  (%rdx),           %ymm4, %ymm4
        vmulpd  32(%rdx),         %ymm5, %ymm5
        vmulpd  64(%rdx),         %ymm6, %ymm6
        vmulpd  96(%rdx),         %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

.Llt16:
        # ---------------- 8 doubles ----------------
        cmpq    $8, %rcx
        jb      .Llt8
        vmovupd (%rsi),           %ymm4
        vmovupd 32(%rsi),         %ymm5
        vmulpd  (%rdx),           %ymm4, %ymm4
        vmulpd  32(%rdx),         %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx

.Llt8:
        # ---------------- 4 doubles (one full YMM) ----------------
        cmpq    $4, %rcx
        jb      .Llt4
        vmovupd (%rsi),           %ymm4
        vmovupd (%rdx),           %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2       # full-width add, no lanes lost
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx

.Llt4:
        # ---------------- 2 doubles ----------------
        cmpq    $2, %rcx
        jb      .Llt2
        vmovupd (%rsi),           %xmm4    # upper 128 bits of ymm4 = 0
        vmovupd (%rdx),           %xmm5
        vmulpd  %xmm5, %xmm4, %xmm4       # lanes 2,3 stay 0
        vaddpd  %ymm4, %ymm2, %ymm2       # FULL-width add: lanes 2,3 untouched
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rcx

.Llt2:
        # ---------------- 1 double ----------------
        cmpq    $1, %rcx
        jb      .Lreduce
        vmovsd  (%rsi),           %xmm4    # exactly 8 bytes; upper lanes = 0
        vmovsd  (%rdx),           %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddpd  %ymm4, %ymm2, %ymm2       # FULL-width add: lanes 1..3 untouched

.Lreduce:
        # ---------------- horizontal reduction (done only once) ----------------
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0       # ymm0 = [a0, a1, a2, a3]

        vextractf128 $1, %ymm0, %xmm1     # xmm1 = [a2, a3]
        vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [a0+a2, a1+a3]
        vpermilpd $1, %xmm0, %xmm1        # xmm1[0] = a1+a3
        vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = total sum

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
