# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)
# GNU as, AT&T syntax, x86-64 SysV. Uses SSE2 scalar ops only. No calls.
#
# Stack frame (rsp-relative):
#    0 PREVP[7]   56 QM[7]   112 QP[7]
#  168 UL[5]     208 UR[5]   248 FL[5]   288 FR[5]   328 US[5]
#  368 tiny  376 smalldens  384 smallpres  392 cvisc
#  400 f (flattening)  408 hll flag  416 SL  424 SR  432 cL  440 cR
#  448 qs  488 ps  496 den  504 S  512 n  520 d  528 uK  536 pK  544 avisc  552 ea

    .text

    .macro STATE B, UO, FO
    movsd \B(%rsp), %xmm0          # rho
    movsd (\B+8)(%rsp), %xmm1      # u
    movsd (\B+16)(%rsp), %xmm2     # vy
    movsd (\B+24)(%rsp), %xmm3     # vz
    movsd (\B+32)(%rsp), %xmm4     # p
    movsd (\B+48)(%rsp), %xmm5     # rhoe
    movsd %xmm0, (\UO)(%rsp)                 # U0 = rho
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6                       # rho*u
    movsd %xmm6, (\UO+8)(%rsp)               # U1
    movapd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, (\UO+16)(%rsp)              # U2
    movapd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, (\UO+24)(%rsp)              # U3
    movapd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movapd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9                      # u2
    movsd c_half(%rip), %xmm10
    mulsd %xmm0, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm5, %xmm10                      # U4
    movsd %xmm10, (\UO+32)(%rsp)
    movsd %xmm6, (\FO)(%rsp)                 # F0
    movapd %xmm6, %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm4, %xmm11
    movsd %xmm11, (\FO+8)(%rsp)              # F1
    movapd %xmm6, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm11, (\FO+16)(%rsp)             # F2
    movapd %xmm6, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, (\FO+24)(%rsp)             # F3
    movapd %xmm10, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, (\FO+32)(%rsp)             # F4
    .endm

    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $640, %rsp

    movq %rdi, %r15                # n
    movq %rsi, %r12                # q
    movq %rdx, %r13                # shock
    movq %rcx, %rbp                # hybrid
    movq %r8, %r14                 # flux
    movsd %xmm0, 368(%rsp)         # tiny
    movsd %xmm1, 376(%rsp)         # smalldens
    movsd %xmm2, 384(%rsp)         # smallpres
    movsd %xmm3, 392(%rsp)         # cvisc
    movq $-1, %rbx                 # c = -1

.Lcell:
    # ---------------- flattening(c) -> 400(%rsp) ----------------
    movq %rbx, %rax
    imulq $56, %rax, %rax
    addq %r12, %rax
    addq $168, %rax               # &Q(c-1,0)
    movsd c_one(%rip), %xmm15     # m = 1.0
    movq $3, %rcx
.Lflat:
    movsd 88(%rax), %xmm0
    subsd -24(%rax), %xmm0        # dp = P(ii+1)-P(ii-1)
    movsd 144(%rax), %xmm1
    subsd -80(%rax), %xmm1        # dp2 = P(ii+2)-P(ii-2)
    andpd absmask(%rip), %xmm0    # ad
    andpd absmask(%rip), %xmm1    # ad2
    movapd %xmm1, %xmm2
    maxsd c_1e99(%rip), %xmm2     # max(ad2,1e-99)
    movapd %xmm0, %xmm5
    divsd %xmm2, %xmm5            # beta
    movsd 40(%rax), %xmm6
    mulsd 32(%rax), %xmm6         # GAMC*P
    movapd %xmm0, %xmm7
    divsd %xmm6, %xmm7            # z
    movsd c_085(%rip), %xmm8
    subsd %xmm5, %xmm8            # 0.85-beta
    divsd c_divf(%rip), %xmm8     # f
    minsd c_one(%rip), %xmm8      # f<1?f:1
    maxsd c_zero(%rip), %xmm8     # f>0?f:0
    movsd -48(%rax), %xmm9        # VELX(ii-1)
    ucomisd 64(%rax), %xmm9       # ja iff VELX(ii-1) > VELX(ii+1)
    ja .Lflat_t
    movsd c_one(%rip), %xmm8
    jmp .Lflat_j
.Lflat_t:
    movsd c_075(%rip), %xmm10
    subsd %xmm7, %xmm10           # 0.75-z
    divsd c_half(%rip), %xmm10    # fz
    minsd c_one(%rip), %xmm10
    maxsd %xmm10, %xmm8           # f>fz?f:fz
.Lflat_j:
    minsd %xmm8, %xmm15           # m<f?m:f
    addq $56, %rax
    decq %rcx
    jnz .Lflat
    movsd %xmm15, 400(%rsp)

    # ---------------- reconstruct(c, f) -> QM, QP ----------------
    movq %rbx, %rax
    imulq $56, %rax, %rax
    addq %r12, %rax
    addq $224, %rax               # &Q(c,0)
    xorl %edx, %edx
.Lrec:
    movsd 0(%rax,%rdx), %xmm2     # s2
    movsd -56(%rax,%rdx), %xmm1   # s1
    movsd -112(%rax,%rdx), %xmm0  # s0
    movsd 56(%rax,%rdx), %xmm3    # s3
    movsd 112(%rax,%rdx), %xmm4   # s4

    # b1 -> xmm6
    movsd c_two(%rip), %xmm5
    mulsd %xmm1, %xmm5            # 2 s1
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6            # t
    mulsd %xmm6, %xmm6
    mulsd c_1312(%rip), %xmm6
    movsd c_four(%rip), %xmm7
    mulsd %xmm1, %xmm7            # 4 s1
    movapd %xmm0, %xmm8
    subsd %xmm7, %xmm8
    movsd c_three(%rip), %xmm9
    mulsd %xmm2, %xmm9            # 3 s2
    addsd %xmm9, %xmm8            # u
    mulsd %xmm8, %xmm8
    mulsd c_025(%rip), %xmm8
    addsd %xmm8, %xmm6            # b1

    # b2 -> xmm10
    movsd c_two(%rip), %xmm5
    mulsd %xmm2, %xmm5            # 2 s2
    movapd %xmm1, %xmm10
    subsd %xmm5, %xmm10
    addsd %xmm3, %xmm10           # t
    mulsd %xmm10, %xmm10
    mulsd c_1312(%rip), %xmm10
    movapd %xmm1, %xmm8
    subsd %xmm3, %xmm8            # u = s1-s3
    mulsd %xmm8, %xmm8
    mulsd c_025(%rip), %xmm8
    addsd %xmm8, %xmm10           # b2

    # b3 -> xmm11
    movsd c_two(%rip), %xmm5
    mulsd %xmm3, %xmm5            # 2 s3
    movapd %xmm2, %xmm11
    subsd %xmm5, %xmm11
    addsd %xmm4, %xmm11           # t
    mulsd %xmm11, %xmm11
    mulsd c_1312(%rip), %xmm11
    movsd c_three(%rip), %xmm8
    mulsd %xmm2, %xmm8            # 3 s2
    movsd c_four(%rip), %xmm9
    mulsd %xmm3, %xmm9            # 4 s3
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8            # u
    mulsd %xmm8, %xmm8
    mulsd c_025(%rip), %xmm8
    addsd %xmm8, %xmm11           # b3

    # tau = |b1-b3| -> xmm12
    movapd %xmm6, %xmm12
    subsd %xmm11, %xmm12
    andpd absmask(%rip), %xmm12

    # b1p -> xmm14
    movapd %xmm6, %xmm13
    addsd c_1e36(%rip), %xmm13
    movapd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    addsd c_one(%rip), %xmm14
    # b2p -> xmm15
    movapd %xmm10, %xmm13
    addsd c_1e36(%rip), %xmm13
    movapd %xmm12, %xmm15
    divsd %xmm13, %xmm15
    addsd c_one(%rip), %xmm15
    # b3p -> xmm7
    movapd %xmm11, %xmm13
    addsd c_1e36(%rip), %xmm13
    movapd %xmm12, %xmm7
    divsd %xmm13, %xmm7
    addsd c_one(%rip), %xmm7

    # ---- up ----
    movsd c_01(%rip), %xmm5
    mulsd %xmm14, %xmm5           # a1
    movsd c_06(%rip), %xmm6
    mulsd %xmm15, %xmm6           # a2
    movsd c_03(%rip), %xmm8
    mulsd %xmm7, %xmm8            # a3
    movapd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm8, %xmm9
    movsd c_one(%rip), %xmm10
    divsd %xmm9, %xmm10           # inv
    mulsd %xmm10, %xmm5           # inv*a1
    mulsd %xmm10, %xmm6           # inv*a2
    mulsd %xmm10, %xmm8           # inv*a3
    # P0 = 2/6 s0 - 7/6 s1 + 11/6 s2
    movsd c_k26(%rip), %xmm9
    mulsd %xmm0, %xmm9
    movsd c_km76(%rip), %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm11, %xmm9
    movsd c_k116(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm5            # T0
    # P1 = -1/6 s1 + 5/6 s2 + 2/6 s3
    movsd c_km16(%rip), %xmm9
    mulsd %xmm1, %xmm9
    movsd c_k56(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm9
    movsd c_k26(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm6            # T1
    # P2 = 2/6 s2 + 5/6 s3 - 1/6 s4
    movsd c_k26(%rip), %xmm9
    mulsd %xmm2, %xmm9
    movsd c_k56(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    movsd c_km16(%rip), %xmm11
    mulsd %xmm4, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm8            # T2
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm5            # up
    movsd 400(%rsp), %xmm9        # f
    mulsd %xmm9, %xmm5
    movsd c_one(%rip), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm5
    movsd %xmm5, 112(%rsp,%rdx)   # QP[v]

    # ---- um ----
    movsd c_03(%rip), %xmm5
    mulsd %xmm14, %xmm5           # a1
    movsd c_06(%rip), %xmm6
    mulsd %xmm15, %xmm6           # a2
    movsd c_01(%rip), %xmm8
    mulsd %xmm7, %xmm8            # a3
    movapd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm8, %xmm9
    movsd c_one(%rip), %xmm10
    divsd %xmm9, %xmm10           # inv
    mulsd %xmm10, %xmm5
    mulsd %xmm10, %xmm6
    mulsd %xmm10, %xmm8
    # Q0 = -1/6 s0 + 5/6 s1 + 2/6 s2
    movsd c_km16(%rip), %xmm9
    mulsd %xmm0, %xmm9
    movsd c_k56(%rip), %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm11, %xmm9
    movsd c_k26(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm5            # T0
    # Q1 = 2/6 s1 + 5/6 s2 - 1/6 s3
    movsd c_k26(%rip), %xmm9
    mulsd %xmm1, %xmm9
    movsd c_k56(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm9
    movsd c_km16(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm6            # T1
    # Q2 = 11/6 s2 - 7/6 s3 + 2/6 s4
    movsd c_k116(%rip), %xmm9
    mulsd %xmm2, %xmm9
    movsd c_km76(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    movsd c_k26(%rip), %xmm11
    mulsd %xmm4, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm8            # T2
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm5            # um
    movsd 400(%rsp), %xmm9
    mulsd %xmm9, %xmm5
    movsd c_one(%rip), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm5
    movsd %xmm5, 56(%rsp,%rdx)    # QM[v]

    # ---- monotonicity check ----
    movsd 112(%rsp,%rdx), %xmm5   # up
    movsd 56(%rsp,%rdx), %xmm6    # um
    movapd %xmm5, %xmm7
    subsd %xmm2, %xmm7            # up - s2
    movapd %xmm2, %xmm8
    subsd %xmm6, %xmm8            # s2 - um
    mulsd %xmm8, %xmm7
    xorpd %xmm9, %xmm9
    ucomisd %xmm7, %xmm9          # CF=1 iff 0 < p (or unordered)
    jb .Lrec_ok
    movsd %xmm2, 112(%rsp,%rdx)
    movsd %xmm2, 56(%rsp,%rdx)
.Lrec_ok:
    addq $8, %rdx
    cmpq $56, %rdx
    jne .Lrec

    # density / pressure floors
    movsd 376(%rsp), %xmm0
    maxsd 112(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 384(%rsp), %xmm0
    maxsd 144(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 376(%rsp), %xmm0
    maxsd 56(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 384(%rsp), %xmm0
    maxsd 88(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)

    # ---------------- riemann + viscosity for c >= 0 ----------------
    cmpq $0, %rbx
    jl .Lcopy

    movq %rbx, %r9
    imulq $40, %r9, %r9
    addq %r14, %r9                # F = flux + 5c

    # hll flag
    movq $0, 408(%rsp)
    testq %rbp, %rbp
    jz .Lhll_done
    movq (%r13,%rbx,8), %rax
    testq %rax, %rax
    jnz .Lhll_set
    movq 8(%r13,%rbx,8), %rax
    testq %rax, %rax
    jz .Lhll_done
.Lhll_set:
    movq $1, 408(%rsp)
.Lhll_done:

    # small-state check: 0 < x < tiny -> F = 0
    movsd 368(%rsp), %xmm1
    xorpd %xmm2, %xmm2
    movsd 0(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe .Ltc1
    ucomisd %xmm2, %xmm0
    ja .Lzero
.Ltc1:
    movsd 56(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe .Ltc2
    ucomisd %xmm2, %xmm0
    ja .Lzero
.Ltc2:
    movsd 32(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe .Ltc3
    ucomisd %xmm2, %xmm0
    ja .Lzero
.Ltc3:
    movsd 88(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe .Ltc4
    ucomisd %xmm2, %xmm0
    ja .Lzero
.Ltc4:

    STATE 0, 168, 248            # left state  -> UL, FL
    STATE 56, 208, 288           # right state -> UR, FR

    # cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR)
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 432(%rsp)
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 440(%rsp)

    # SL = min(uL-cL, uR-cR)
    movsd 8(%rsp), %xmm0
    subsd 432(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 440(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 416(%rsp)
    # SR = max(uL+cL, uR+cR)
    movsd 8(%rsp), %xmm0
    addsd 432(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 440(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 424(%rsp)

    cmpq $0, 408(%rsp)
    jne .Lhll

    # ---------------- HLLC ----------------
    movsd 416(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0          # SL >= 0 ?
    jae .Lcopy_fl

    # qs numerator and denominator
    movsd 56(%rsp), %xmm0         # rR
    mulsd 64(%rsp), %xmm0         # rR*uR
    movsd 424(%rsp), %xmm1        # SR
    subsd 64(%rsp), %xmm1         # nR = SR-uR
    mulsd %xmm1, %xmm0            # (rR*uR)*(SR-uR)
    movsd 0(%rsp), %xmm2          # rL
    mulsd 8(%rsp), %xmm2          # rL*uL
    movsd 416(%rsp), %xmm3       # SL
    subsd 8(%rsp), %xmm3          # nL = SL-uL
    mulsd %xmm3, %xmm2            # (rL*uL)*(SL-uL)
    subsd %xmm2, %xmm0
    addsd 32(%rsp), %xmm0         # + pL
    subsd 88(%rsp), %xmm0         # - pR
    movsd 56(%rsp), %xmm4         # rR
    mulsd %xmm1, %xmm4            # rR*(SR-uR)
    movsd 0(%rsp), %xmm5          # rL
    mulsd %xmm3, %xmm5            # rL*(SL-uL)
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm0            # qs
    movsd %xmm0, 448(%rsp)

    # ps = rL*nL*(qs-uL) + pL
    movsd 0(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    movsd 448(%rsp), %xmm7
    subsd 8(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd 32(%rsp), %xmm6
    movsd %xmm6, 488(%rsp)

    xorpd %xmm1, %xmm1
    movsd 448(%rsp), %xmm0
    ucomisd %xmm1, %xmm0          # qs >= 0 ?
    jae .Lbr_L
    movsd 424(%rsp), %xmm0
    ucomisd %xmm1, %xmm0          # SR >= 0 ?
    jae .Lbr_R
    jmp .Lcopy_fr

.Lbr_L:
    movsd 416(%rsp), %xmm0
    movsd %xmm0, 504(%rsp)        # S = SL
    movsd 416(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)        # n = SL-uL
    movsd 416(%rsp), %xmm0
    subsd 448(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)        # d = SL-qs
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)        # uK = uL
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)        # pK = pL
    leaq 168(%rsp), %r10          # U = UL
    leaq 248(%rsp), %r11          # FF = FL
    jmp .Lcommon

.Lbr_R:
    movsd 424(%rsp), %xmm0
    movsd %xmm0, 504(%rsp)        # S = SR
    movsd 424(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)        # n = SR-uR
    movsd 424(%rsp), %xmm0
    subsd 448(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)        # d = SR-qs
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)        # uK = uR
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)        # pK = pR
    leaq 208(%rsp), %r10          # U = UR
    leaq 288(%rsp), %r11          # FF = FR

.Lcommon:
    # US0 = U0*n/d
    movsd (%r10), %xmm0
    mulsd 512(%rsp), %xmm0
    divsd 520(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    # US1 = US0*qs
    movsd 448(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 336(%rsp)
    # US2 = U2*n/d
    movsd 16(%r10), %xmm0
    mulsd 512(%rsp), %xmm0
    divsd 520(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    # US3 = U3*n/d
    movsd 24(%r10), %xmm0
    mulsd 512(%rsp), %xmm0
    divsd 520(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    # US4 = U4*n/d + (ps*qs - pK*uK)/d
    movsd 32(%r10), %xmm0
    mulsd 512(%rsp), %xmm0
    divsd 520(%rsp), %xmm0
    movsd 488(%rsp), %xmm1
    mulsd 448(%rsp), %xmm1
    movsd 536(%rsp), %xmm2
    mulsd 528(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd 520(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 360(%rsp)
    # F[v] = FF[v] + S*(US[v]-U[v])
    xorl %edx, %edx
.Lfl:
    movsd 328(%rsp,%rdx), %xmm0
    subsd (%r10,%rdx), %xmm0
    mulsd 504(%rsp), %xmm0
    addsd (%r11,%rdx), %xmm0
    movsd %xmm0, (%r9,%rdx)
    addq $8, %rdx
    cmpq $40, %rdx
    jne .Lfl
    jmp .Lvisc

# ---------------- HLL ----------------
.Lhll:
    movsd 416(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0          # SL > 0 ?
    ja .Lcopy_fl
    movsd 424(%rsp), %xmm0
    ucomisd %xmm0, %xmm1          # 0 > SR ?
    ja .Lcopy_fr
    movsd 424(%rsp), %xmm0
    subsd 416(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)        # SR-SL
    movsd 424(%rsp), %xmm7
    mulsd 416(%rsp), %xmm7        # SR*SL
    xorl %edx, %edx
.Lhl:
    movsd 424(%rsp), %xmm0
    mulsd 248(%rsp,%rdx), %xmm0   # SR*FL
    movsd 416(%rsp), %xmm1
    mulsd 288(%rsp,%rdx), %xmm1   # SL*FR
    subsd %xmm1, %xmm0
    movsd 208(%rsp,%rdx), %xmm2
    subsd 168(%rsp,%rdx), %xmm2   # UR-UL
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd 496(%rsp), %xmm0
    movsd %xmm0, (%r9,%rdx)
    addq $8, %rdx
    cmpq $40, %rdx
    jne .Lhl
    jmp .Lvisc

# ---------------- flux copies / zero ----------------
.Lcopy_fl:
    xorl %edx, %edx
.Lcpfl:
    movsd 248(%rsp,%rdx), %xmm0
    movsd %xmm0, (%r9,%rdx)
    addq $8, %rdx
    cmpq $40, %rdx
    jne .Lcpfl
    jmp .Lvisc

.Lcopy_fr:
    xorl %edx, %edx
.Lcpfr:
    movsd 288(%rsp,%rdx), %xmm0
    movsd %xmm0, (%r9,%rdx)
    addq $8, %rdx
    cmpq $40, %rdx
    jne .Lcpfr
    jmp .Lvisc

.Lzero:
    movq $0, 0(%r9)
    movq $0, 8(%r9)
    movq $0, 16(%r9)
    movq $0, 24(%r9)
    movq $0, 32(%r9)
    jmp .Lvisc

# ---------------- artificial viscosity ----------------
.Lvisc:
    movq %rbx, %rax
    imulq $56, %rax, %rax
    addq %r12, %rax
    addq $168, %rax               # a = &Q(c-1,0), b = a+56
    # avisc = cvisc * max(a.vx - b.vx, 0)
    movsd 8(%rax), %xmm0
    subsd 64(%rax), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 392(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)
    # ea -> 552(%rsp)
    movsd 8(%rax), %xmm1
    mulsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    mulsd 16(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rax), %xmm2
    mulsd 24(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 0(%rax), %xmm2
    mulsd c_half(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd 48(%rax), %xmm2
    movsd %xmm2, 552(%rsp)
    # eb -> xmm2
    movsd 64(%rax), %xmm1
    mulsd 64(%rax), %xmm1
    movsd 72(%rax), %xmm2
    mulsd 72(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 80(%rax), %xmm2
    mulsd 80(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 56(%rax), %xmm2
    mulsd c_half(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd 104(%rax), %xmm2
    # F0 += avisc*(a0-b0)
    movsd 0(%rax), %xmm3
    subsd 56(%rax), %xmm3
    mulsd 544(%rsp), %xmm3
    addsd 0(%r9), %xmm3
    movsd %xmm3, 0(%r9)
    # F1 += avisc*(a0*vxa - b0*vxb)
    movsd 0(%rax), %xmm3
    mulsd 8(%rax), %xmm3
    movsd 56(%rax), %xmm4
    mulsd 64(%rax), %xmm4
    subsd %xmm4, %xmm3
    mulsd 544(%rsp), %xmm3
    addsd 8(%r9), %xmm3
    movsd %xmm3, 8(%r9)
    # F2 += avisc*(a0*vya - b0*vyb)
    movsd 0(%rax), %xmm3
    mulsd 16(%rax), %xmm3
    movsd 56(%rax), %xmm4
    mulsd 72(%rax), %xmm4
    subsd %xmm4, %xmm3
    mulsd 544(%rsp), %xmm3
    addsd 16(%r9), %xmm3
    movsd %xmm3, 16(%r9)
    # F3 += avisc*(a0*vza - b0*vzb)
    movsd 0(%rax), %xmm3
    mulsd 24(%rax), %xmm3
    movsd 56(%rax), %xmm4
    mulsd 80(%rax), %xmm4
    subsd %xmm4, %xmm3
    mulsd 544(%rsp), %xmm3
    addsd 24(%r9), %xmm3
    movsd %xmm3, 24(%r9)
    # F4 += avisc*(ea - eb)
    movsd 552(%rsp), %xmm3
    subsd %xmm2, %xmm3
    mulsd 544(%rsp), %xmm3
    addsd 32(%r9), %xmm3
    movsd %xmm3, 32(%r9)

# ---------------- PREVP = QP ----------------
.Lcopy:
    xorl %edx, %edx
.Lcp:
    movsd 112(%rsp,%rdx), %xmm0
    movsd %xmm0, (%rsp,%rdx)
    addq $8, %rdx
    cmpq $56, %rdx
    jne .Lcp

    incq %rbx
    cmpq %r15, %rbx
    jle .Lcell

    addq $640, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .p2align 4
absmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
c_zero:   .double 0.0
c_one:    .double 1.0
c_half:   .double 0.5
c_two:    .double 2.0
c_three:  .double 3.0
c_four:   .double 4.0
c_025:    .double 0.25
c_085:    .double 0.85
c_075:    .double 0.75
c_divf:   .double 0.09999999999999998      # 0.85 - 0.75 in double
c_1e99:   .double 1e-99
c_1e36:   .double 1e-36
c_1312:   .double 1.0833333333333333       # 13/12
c_01:     .double 0.1
c_06:     .double 0.6
c_03:     .double 0.3
c_k26:    .double 0.33333333333333331      # 2/6
c_km16:   .double -0.16666666666666666     # -1/6
c_k56:    .double 0.83333333333333337      # 5/6
c_km76:   .double -1.1666666666666667      # -7/6
c_k116:   .double 1.8333333333333333       # 11/6

    .section .note.GNU-stack,"",@progbits
