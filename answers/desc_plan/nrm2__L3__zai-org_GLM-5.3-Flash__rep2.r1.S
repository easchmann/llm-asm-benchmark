# double nrm2(long n, const double *x)
# System V AMD64 (Linux): n in RDI, x in RSI, double result -> XMM0.
# Plain AVX (VEX): no FMA3, no AVX-512. All loads use unaligned forms.
        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        # ---- zero the accumulators ----------------------------------------
        vpxor   %ymm1, %ymm1, %ymm1        # acc0
        vmovapd %ymm1, %ymm2               # acc1
        vmovapd %ymm1, %ymm3               # acc2
        vmovapd %ymm1, %ymm4               # acc3
        vpxor   %xmm6, %xmm6, %xmm6        # tail accumulator (pairs + scalar)

        # R8 = number of elements still to process (starts at n)
        mov     %rdi, %r8

        # ---- main loop: 16 doubles (128 bytes) per iteration ---------------
        .p2align 4
.Lloop16:
        cmp     $16, %r8
        jb      .Lrem8
        vmovupd    0(%rsi), %ymm0
        vmulpd     %ymm0, %ymm0, %ymm0
        vaddpd     %ymm0, %ymm1, %ymm1
        vmovupd   32(%rsi), %ymm0
        vmulpd     %ymm0, %ymm0, %ymm0
        vaddpd     %ymm0, %ymm2, %ymm2
        vmovupd   64(%rsi), %ymm0
        vmulpd     %ymm0, %ymm0, %ymm0
        vaddpd     %ymm0, %ymm3, %ymm3
        vmovupd   96(%rsi), %ymm0
        vmulpd     %ymm0, %ymm0, %ymm0
        vaddpd     %ymm0, %ymm4, %ymm4
        add     $128, %rsi
        sub     $16, %r8
        jmp     .Lloop16

        # ---- one optional block of 8 doubles --------------------------------
.Lrem8:
        cmp     $8, %r8
        jb      .Lrem2
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        add     $32, %rsi
        sub     $8, %r8

        # ---- pairs of doubles (VEX-128) --------------------------------------
.Lrem2:
        cmp     $2, %r8
        jb      .Lrem1
.Lpair:
        vmovupd (%rsi), %xmm7
        vmulpd  %xmm7, %xmm7, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        add     $16, %rsi
        sub     $2, %r8
        cmp     $2, %r8
        jae     .Lpair

        # ---- one optional final element ---------------------------------------
.Lrem1:
        cmp     $1, %r8
        jb      .Lreduce
        vmovsd  (%rsi), %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6

        # ---- horizontal reduction ----------------------------------------------
.Lreduce:
        vaddpd  %ymm1, %ymm2, %ymm0        # ymm0 = ymm2 + ymm1
        vaddpd  %ymm0, %ymm3, %ymm0        # ymm0 += ymm3
        vaddpd  %ymm0, %ymm4, %ymm0        # ymm0 += ymm4  (lanes L0..L3)
        vextractf128 $1, %ymm0, %xmm5      # xmm5 = high half [L2, L3]
        vaddpd  %xmm5, %xmm0, %xmm0        # xmm0 = [L0+L2, L1+L3]
        vpermilpd $1, %xmm0, %xmm5         # xmm5[0] = L1+L3
        vaddsd  %xmm0, %xmm5, %xmm5        # total of all four lanes
        vaddsd  %xmm6, %xmm5, %xmm5        # add tail sum (pairs + scalar)
        vsqrtsd %xmm5, %xmm0, %xmm0        # sqrt(sum of squares)
        vzeroupper
        ret
        .size   nrm2, .-nrm2
