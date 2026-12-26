# spark_faceflux - x86-64 SysV, GNU as (AT&T syntax)
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)
#
# Stack layout (relative to %rsp after prologue):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 (0.85-0.75)
#   64  : prevP[7]  (Q+ of cell C-1, used as V_L)
#   128 : curP[7]
#   192 : curM[7]   (Q- of cell C, used as V_R)
#   256 : FL[5], 304 : FR[5], 352 : UL[5], 400 : UR[5], 448 : Fout[5]
#   496 : EL, 504 : ER, 512 : SL, 520 : SR

        .text

# ---------------------------------------------------------------
.macro TINYCHK off
        movsd   \off(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     1f
        ucomisd %xmm6, %xmm0
        jb      .Lzero
1:
.endm

.macro SIDE base, eoff, uoff, foff
        movsd   \base(%rsp), %xmm0
        movsd   \base+8(%rsp), %xmm1
        movsd   \base+16(%rsp), %xmm2
        movsd   \base+24(%rsp), %xmm3
        movapd  %xmm1, %xmm4
        mulsd   %xmm1, %xmm4
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        movsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   %xmm5, %xmm4
        addsd   \base+48(%rsp), %xmm4
        movsd   %xmm4, \eoff(%rsp)
        movsd   %xmm0, \uoff(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \uoff+8(%rsp)
        movsd   %xmm5, \foff(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \uoff+16(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \uoff+24(%rsp)
        movsd   %xmm4, \uoff+32(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   \base+32(%rsp), %xmm6
        movsd   %xmm6, \foff+8(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \foff+16(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \foff+24(%rsp)
        addsd   \base+32(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, \foff+32(%rsp)
.endm

# HLLC star-state flux: Fout = F + S*(U* - U)
# xmm4 = q*, xmm5 = p*, sreg = S, nreg = N
.macro STAR sreg, nreg, base, uoff, foff, eoff
        movapd  \sreg, %xmm7
        subsd   %xmm4, %xmm7                    # D
        movsd   \base(%rsp), %xmm8
        mulsd   \nreg, %xmm8
        divsd   %xmm7, %xmm8                    # rho N / D
        movapd  %xmm8, %xmm9
        subsd   \uoff(%rsp), %xmm9
        mulsd   \sreg, %xmm9
        addsd   \foff(%rsp), %xmm9
        movsd   %xmm9, 448(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm4, %xmm9
        subsd   \uoff+8(%rsp), %xmm9
        mulsd   \sreg, %xmm9
        addsd   \foff+8(%rsp), %xmm9
        movsd   %xmm9, 456(%rsp)
        movsd   \base(%rsp), %xmm9
        mulsd   \base+16(%rsp), %xmm9
        mulsd   \nreg, %xmm9
        divsd   %xmm7, %xmm9
        subsd   \uoff+16(%rsp), %xmm9
        mulsd   \sreg, %xmm9
        addsd   \foff+16(%rsp), %xmm9
        movsd   %xmm9, 464(%rsp)
        movsd   \base(%rsp), %xmm9
        mulsd   \base+24(%rsp), %xmm9
        mulsd   \nreg, %xmm9
        divsd   %xmm7, %xmm9
        subsd   \uoff+24(%rsp), %xmm9
        mulsd   \sreg, %xmm9
        addsd   \foff+24(%rsp), %xmm9
        movsd   %xmm9, 472(%rsp)
        movsd   \eoff(%rsp), %xmm9
        mulsd   \nreg, %xmm9
        movapd  %xmm5, %xmm10
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm9
        movsd   \base+32(%rsp), %xmm10
        mulsd   \base+8(%rsp), %xmm10
        subsd   %xmm10, %xmm9
        divsd   %xmm7, %xmm9
        subsd   \uoff+32(%rsp), %xmm9
        mulsd   \sreg, %xmm9
        addsd   \foff+32(%rsp), %xmm9
        movsd   %xmm9, 480(%rsp)
.endm

.macro WCELL preg, w0, w1, w2, w3, w4
        movsd   (\preg), \w0
        movsd   8(\preg), \w4
        mulsd   \w4, \w4
        movsd   16(\preg), \w1
        mulsd   \w1, \w1
        addsd   \w1, \w4
        movsd   24(\preg), \w1
        mulsd   \w1, \w1
        addsd   \w1, \w4
        movsd   .Lhalf(%rip), \w1
        mulsd   \w0, \w1
        mulsd   \w1, \w4
        addsd   48(\preg), \w4
        movapd  \w0, \w1
        mulsd   8(\preg), \w1
        movapd  \w0, \w2
        mulsd   16(\preg), \w2
        movapd  \w0, \w3
        mulsd   24(\preg), \w3
.endm
# ---------------------------------------------------------------

        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $568, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movsd   .Lc085(%rip), %xmm4
        subsd   .Lc075(%rip), %xmm4
        movsd   %xmm4, 32(%rsp)

        movq    %rdi, %r13              # n
        movq    %rsi, %r14              # q
        movq    %rdx, %rbx              # shock
        movq    %rcx, %rbp              # hybrid
        movq    %r8, %r15               # flux output pointer
        movq    $-1, %r12               # C
        leaq    168(%r14), %r9          # pointer to cell -1

.Lcell:
        # ---------------- flattening ----------------
        movsd   .Lone(%rip), %xmm15
        leaq    -56(%r9), %r10
        movl    $3, %ecx
.Lflat:
        movsd   88(%r10), %xmm0
        subsd   -24(%r10), %xmm0
        andpd   .Labsmask(%rip), %xmm0          # dp
        movsd   144(%r10), %xmm1
        subsd   -80(%r10), %xmm1
        andpd   .Labsmask(%rip), %xmm1
        maxsd   .Leta(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    # b
        movsd   .Lone(%rip), %xmm6              # ft = 1
        movsd   64(%r10), %xmm3
        ucomisd -48(%r10), %xmm3
        jae     .Lflat_done
        movsd   .Lc085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   32(%rsp), %xmm4
        minsd   .Lone(%rip), %xmm4
        xorpd   %xmm5, %xmm5
        maxsd   %xmm5, %xmm4                    # a
        movsd   40(%r10), %xmm3
        mulsd   32(%r10), %xmm3                 # gamma*p
        movapd  %xmm0, %xmm5
        divsd   %xmm3, %xmm5                    # Z
        movsd   .Lc075(%rip), %xmm6
        subsd   %xmm5, %xmm6
        divsd   .Lc05(%rip), %xmm6
        minsd   .Lone(%rip), %xmm6
        maxsd   %xmm4, %xmm6
.Lflat_done:
        minsd   %xmm6, %xmm15
        addq    $56, %r10
        decl    %ecx
        jnz     .Lflat

        movsd   .Lone(%rip), %xmm14
        subsd   %xmm15, %xmm14                  # 1 - f

        # ---------------- reconstruction ----------------
        xorl    %ecx, %ecx
        movq    %r9, %r10
.Lrec:
        movsd   -112(%r10), %xmm0               # qm2
        movsd   -56(%r10), %xmm1                # qm1
        movsd   (%r10), %xmm2                   # q0
        movsd   56(%r10), %xmm3                 # q1
        movsd   112(%r10), %xmm4                # q2

        # beta1 -> xmm5
        movapd  %xmm1, %xmm6
        addsd   %xmm1, %xmm6
        movapd  %xmm0, %xmm5
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc1312(%rip), %xmm5
        movsd   .Lc4(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm0, %xmm7
        subsd   %xmm6, %xmm7
        movsd   .Lc3(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        addsd   %xmm7, %xmm5
        # beta2 -> xmm6
        movapd  %xmm2, %xmm7
        addsd   %xmm2, %xmm7
        movapd  %xmm1, %xmm6
        subsd   %xmm7, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1312(%rip), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        # beta3 -> xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc1312(%rip), %xmm7
        movsd   .Lc3(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        movsd   .Lc4(%rip), %xmm9
        mulsd   %xmm3, %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc025(%rip), %xmm8
        addsd   %xmm8, %xmm7
        # tau5
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labsmask(%rip), %xmm8
        # r_k = 1 + tau5/(beta_k + eps)
        addsd   .Lceps(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .Lone(%rip), %xmm9
        addsd   .Lceps(%rip), %xmm6
        movapd  %xmm8, %xmm10
        divsd   %xmm6, %xmm10
        addsd   .Lone(%rip), %xmm10
        addsd   .Lceps(%rip), %xmm7
        movapd  %xmm8, %xmm11
        divsd   %xmm7, %xmm11
        addsd   .Lone(%rip), %xmm11
        # alphas
        movsd   .Lc01(%rip), %xmm5
        mulsd   %xmm9, %xmm5                    # a1+
        movsd   .Lc06(%rip), %xmm6
        mulsd   %xmm10, %xmm6                   # a2
        movsd   .Lc03(%rip), %xmm7
        mulsd   %xmm11, %xmm7                   # a3+
        movsd   .Lc03(%rip), %xmm8
        mulsd   %xmm9, %xmm8                    # a1-
        movsd   .Lc01(%rip), %xmm12
        mulsd   %xmm11, %xmm12                  # a3-
        # plus weights
        movapd  %xmm5, %xmm9
        addsd   %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        divsd   %xmm9, %xmm5                    # w1+
        movapd  %xmm6, %xmm10
        divsd   %xmm9, %xmm10                   # w2+
        divsd   %xmm9, %xmm7                    # w3+
        # minus weights
        movapd  %xmm8, %xmm9
        addsd   %xmm6, %xmm9
        addsd   %xmm12, %xmm9
        divsd   %xmm9, %xmm8                    # w1-
        divsd   %xmm9, %xmm6                    # w2-
        divsd   %xmm9, %xmm12                   # w3-

        # P1
        movsd   .Lc13(%rip), %xmm11
        mulsd   %xmm0, %xmm11
        movsd   .Lc76(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        subsd   %xmm13, %xmm11
        movsd   .Lc116(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm11
        mulsd   %xmm5, %xmm11
        movapd  %xmm11, %xmm9
        # P2
        movsd   .Lc56(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .Lc16(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        subsd   %xmm13, %xmm11
        movsd   .Lc13(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm9
        # P3
        movsd   .Lc13(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .Lc56(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm11
        movsd   .Lc16(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        subsd   %xmm13, %xmm11
        mulsd   %xmm7, %xmm11
        addsd   %xmm11, %xmm9
        # q+ = f*sum + (1-f)*q0
        mulsd   %xmm15, %xmm9
        movapd  %xmm14, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm5                    # q+

        # M1
        movsd   .Lc56(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .Lc16(%rip), %xmm13
        mulsd   %xmm0, %xmm13
        subsd   %xmm13, %xmm11
        movsd   .Lc13(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm11
        mulsd   %xmm8, %xmm11
        movapd  %xmm11, %xmm9
        # M2
        movsd   .Lc13(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .Lc56(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm11
        movsd   .Lc16(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        subsd   %xmm13, %xmm11
        mulsd   %xmm6, %xmm11
        addsd   %xmm11, %xmm9
        # M3
        movsd   .Lc116(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .Lc76(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        subsd   %xmm13, %xmm11
        movsd   .Lc13(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm11
        mulsd   %xmm12, %xmm11
        addsd   %xmm11, %xmm9
        mulsd   %xmm15, %xmm9
        movapd  %xmm14, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm9                   # q-

        # monotonicity check
        movapd  %xmm5, %xmm11
        subsd   %xmm2, %xmm11
        movapd  %xmm2, %xmm13
        subsd   %xmm9, %xmm13
        mulsd   %xmm13, %xmm11
        xorpd   %xmm13, %xmm13
        ucomisd %xmm11, %xmm13
        jb      .Lrec_keep
        movapd  %xmm2, %xmm5
        movapd  %xmm2, %xmm9
.Lrec_keep:
        movsd   %xmm5, 128(%rsp,%rcx,8)
        movsd   %xmm9, 192(%rsp,%rcx,8)
        addq    $8, %r10
        incl    %ecx
        cmpl    $7, %ecx
        jl      .Lrec

        testq   %r12, %r12
        js      .Lnoface

        # ---------------- face C ----------------
        movsd   64(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
        movsd   96(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)
        movsd   192(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)
        movsd   224(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 224(%rsp)

        xorpd   %xmm7, %xmm7
        movsd   0(%rsp), %xmm6
        TINYCHK 64
        TINYCHK 96
        TINYCHK 192
        TINYCHK 224

        # wave speeds
        movsd   104(%rsp), %xmm0
        mulsd   96(%rsp), %xmm0
        divsd   64(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0                    # cL
        movsd   232(%rsp), %xmm1
        mulsd   224(%rsp), %xmm1
        divsd   192(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1                    # cR
        movsd   72(%rsp), %xmm2                 # uL
        movsd   200(%rsp), %xmm3                # uR
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, 512(%rsp)                # SL
        movapd  %xmm2, %xmm5
        addsd   %xmm0, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm1, %xmm6
        maxsd   %xmm6, %xmm5
        movsd   %xmm5, 520(%rsp)                # SR

        SIDE    64, 496, 352, 256
        SIDE    192, 504, 400, 304

        testq   %rbp, %rbp
        jz      .Lhllc
        movq    (%rbx,%r12,8), %rax
        orq     8(%rbx,%r12,8), %rax
        jnz     .Lhll

.Lhllc:
        movsd   512(%rsp), %xmm0
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jae     .Lcopy_fl
        movsd   520(%rsp), %xmm1
        movapd  %xmm0, %xmm2
        subsd   72(%rsp), %xmm2                 # NL
        movapd  %xmm1, %xmm3
        subsd   200(%rsp), %xmm3                # NR
        movsd   192(%rsp), %xmm4
        mulsd   200(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   64(%rsp), %xmm5
        mulsd   72(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        addsd   96(%rsp), %xmm4
        subsd   224(%rsp), %xmm4                # numerator
        movsd   192(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   64(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm5, %xmm4                    # q*
        movsd   64(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movapd  %xmm4, %xmm6
        subsd   72(%rsp), %xmm6
        mulsd   %xmm6, %xmm5
        addsd   96(%rsp), %xmm5                 # p*
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm4
        jae     .Lstar_l
        ucomisd %xmm6, %xmm1
        jae     .Lstar_r
        jmp     .Lcopy_fr

.Lstar_l:
        STAR    %xmm0, %xmm2, 64, 352, 256, 496
        jmp     .Lvisc
.Lstar_r:
        STAR    %xmm1, %xmm3, 192, 400, 304, 504
        jmp     .Lvisc

.Lhll:
        movsd   512(%rsp), %xmm0
        movsd   520(%rsp), %xmm1
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        ja      .Lcopy_fl
        ucomisd %xmm2, %xmm1
        jb      .Lcopy_fr
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3                    # SR-SL
        movapd  %xmm1, %xmm4
        mulsd   %xmm0, %xmm4                    # SR*SL
        .irp k, 0, 8, 16, 24, 32
        movsd   256+\k(%rsp), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   304+\k(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   400+\k(%rsp), %xmm6
        subsd   352+\k(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 448+\k(%rsp)
        .endr
        jmp     .Lvisc

.Lcopy_fl:
        .irp k, 0, 8, 16, 24, 32
        movsd   256+\k(%rsp), %xmm0
        movsd   %xmm0, 448+\k(%rsp)
        .endr
        jmp     .Lvisc

.Lcopy_fr:
        .irp k, 0, 8, 16, 24, 32
        movsd   304+\k(%rsp), %xmm0
        movsd   %xmm0, 448+\k(%rsp)
        .endr
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        .irp k, 0, 8, 16, 24, 32
        movsd   %xmm0, 448+\k(%rsp)
        .endr

.Lvisc:
        leaq    -56(%r9), %r10                  # cell A = C-1, cell B = C (%r9)
        movsd   8(%r10), %xmm0
        subsd   8(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        movsd   24(%rsp), %xmm2
        mulsd   %xmm0, %xmm2                    # nu
        WCELL   %r10, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7
        WCELL   %r9, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12
        subsd   %xmm8, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   448(%rsp), %xmm3
        movsd   %xmm3, 0(%r15)
        subsd   %xmm9, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   456(%rsp), %xmm4
        movsd   %xmm4, 8(%r15)
        subsd   %xmm10, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   464(%rsp), %xmm5
        movsd   %xmm5, 16(%r15)
        subsd   %xmm11, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   472(%rsp), %xmm6
        movsd   %xmm6, 24(%r15)
        subsd   %xmm12, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   480(%rsp), %xmm7
        movsd   %xmm7, 32(%r15)
        addq    $40, %r15

.Lnoface:
        .irp k, 0, 8, 16, 24, 32, 40, 48
        movq    128+\k(%rsp), %rax
        movq    %rax, 64+\k(%rsp)
        .endr
        addq    $56, %r9
        incq    %r12
        cmpq    %r13, %r12
        jle     .Lcell

        addq    $568, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .balign 16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:   .double 1.0
.Lhalf:  .double 0.5
.Lc05:   .double 0.5
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Leta:   .double 1e-99
.Lceps:  .double 1e-36
.Lc025:  .double 0.25
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc01:   .double 0.1
.Lc03:   .double 0.3
.Lc06:   .double 0.6
.Lc13:   .quad   0x3FD5555555555555     # 1/3
.Lc16:   .quad   0x3FC5555555555555     # 1/6
.Lc56:   .quad   0x3FEAAAAAAAAAAAAB     # 5/6
.Lc76:   .quad   0x3FF2AAAAAAAAAAAB     # 7/6
.Lc116:  .quad   0x3FFD555555555555     # 11/6
.Lc1312: .quad   0x3FF1555555555555     # 13/12

        .section .note.GNU-stack,"",@progbits
