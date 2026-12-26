# dot: double dot(long n, const double *x, const double *y)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Uses AVX (VEX-encoded) 256/128-bit packed doubles plus the scalar tail.
# No AVX-512, no external calls.
#
# Register map (System V):
#   rdi = n, rsi = x, rdx = y, result in xmm0 (lane 0).
#
# Phases and element counts (nothing overlaps, nothing is skipped):
#   A: n/8        iterations of 8 doubles (two vmovupd-ymm per array)
#   B: (n>>1)&3   iterations of 2 doubles (one vmovupd-xmm per array)
#   C: n&1        iteration  of 1 double  (scalar)
#   8*(n/8) + 2*((n>>1)&3) + (n&1) = n
#
# Fix vs. the plan: when reducing ymm1 the high half must be extracted into a
# scratch register (xmm2), not into xmm1, otherwise the low half of ymm1 would
# be destroyed before it is added.

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        # ---- derive the three phase counts from n (in rdi) -----------------
        movq    %rdi, %rcx
        shrq    $3, %rcx            # rcx = n / 8        (8-wide blocks)
        movq    %rdi, %r8
        shrq    $1, %r8
        andq    $3, %r8             # r8  = (n >> 1) & 3 (pairs in n mod 8)
        movq    %rdi, %r9
        andq    $1, %r9             # r9  = n & 1        (odd leftover)

        # ---- zero the accumulators ----------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0     # main accumulator A (4 doubles)
        vxorpd  %ymm1, %ymm1, %ymm1     # main accumulator B (4 doubles)
        vxorpd  %xmm8, %xmm8, %xmm8     # pair accumulator   (2 doubles)
        vxorpd  %xmm10, %xmm10, %xmm10  # scalar accumulator (lane 0)

        # ---- Phase A: 8 doubles per iteration, stride 64 bytes ------------
        testq   %rcx, %rcx
        jz      .LphaseB
        .p2align 4
.LloopA:
        vmovupd (%rsi), %ymm2           # x[8j .. 8j+3]
        vmovupd 32(%rsi), %ymm3         # x[8j+4 .. 8j+7]
        vmovupd (%rdx), %ymm4           # y[8j .. 8j+3]
        vmovupd 32(%rdx), %ymm5         # y[8j+4 .. 8j+7]
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .LloopA

        # ---- Phase B: 2 doubles per iteration, stride 16 bytes ------------
.LphaseB:
        testq   %r8, %r8
        jz      .LphaseC
.LloopB:
        vmovupd (%rsi), %xmm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm8, %xmm8
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %r8
        jnz     .LloopB

        # ---- Phase C: one leftover double ---------------------------------
.LphaseC:
        testq   %r9, %r9
        jz      .Lreduce
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm10, %xmm10

        # ---- Reduce everything into xmm0 lane 0 ---------------------------
.Lreduce:
        # ymm0: fold the high 128 bits into the low 128 -> [a0+a2, a1+a3]
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0

        # ymm1: extract the high half into a scratch register so the low half
        # of ymm1 survives -> xmm1 = [a4+a6, a5+a7]
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1

        vaddpd  %xmm1, %xmm0, %xmm0     # main 8-wide contribution
        vaddpd  %xmm8, %xmm0, %xmm0     # pair accumulator (2 lanes)
        vaddsd  %xmm10, %xmm0, %xmm0    # scalar product (lane 0 only)

        # horizontal sum of the two remaining lanes
        vpermilpd $1, %xmm0, %xmm1      # swap lanes
        vaddsd  %xmm1, %xmm0, %xmm0     # lane 0 = full dot product

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
