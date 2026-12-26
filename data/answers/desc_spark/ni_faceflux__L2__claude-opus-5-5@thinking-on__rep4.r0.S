# ni_faceflux: x-direction face fluxes (flattened WENO5 reconstruction + HLLC/HLL
# Riemann solver + artificial viscosity). GNU as, AT&T syntax, x86-64 SysV.
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#   rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
#   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc

        .set TINY,   0
        .set SDENS,  8
        .set SPRES,  16
        .set CVISC,  24
        .set PREV,   32          # plus state of previous cell (7 doubles)
        .set CURP,   88          # plus state of current cell
        .set CURM,   144         # minus state of current cell
        .set LS,     200         # left side struct (176 bytes)
        .set RS,     376         # right side struct (176 bytes)
        .set QS,     552         # q*
        .set PS,     560         # p*
        .set OUT,    568         # Riemann flux (5 doubles)
        .set FRAME,  616

# side struct layout:
#  0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eps, 56 E, 64 S, 72 N, 80 D,
#  88 F[5], 128 U[5], 168 c

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SDENS(%rsp)
        movsd   %xmm2, SPRES(%rsp)
        movsd   %xmm3, CVISC(%rsp)
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # q
        movq    %rdx, %r14              # shock
        movq    %rcx, %r15              # hybrid
        movq    %r8,  %rbx              # flux pointer (current face)

        leaq    112(%r13), %r10         # pointer to cell -1
        movq    $-1, %rbp               # C

.Lcell:
        # ---------------- flattening coefficient f_C ----------------
        movsd   88(%r10), %xmm0         # p_{C+1}
        subsd   -24(%r10), %xmm0        # - p_{C-1}
        andpd   .LABS(%rip), %xmm0      # dp
        movsd   144(%r10), %xmm1        # p_{C+2}
        subsd   -80(%r10), %xmm1        # - p_{C-2}
        andpd   .LABS(%rip), %xmm1
        maxsd   .LETA(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r10), %xmm3
        mulsd   32(%r10), %xmm3         # gamma*p
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # Z
        movsd   .LC085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        movsd   .LC085(%rip), %xmm6
        subsd   .LC075(%rip), %xmm6
        divsd   %xmm6, %xmm5
        minsd   .LONE(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5            # a
        movsd   .LONE(%rip), %xmm15     # f = 1
        movsd   64(%r10), %xmm0         # u_{C+1}
        ucomisd 8(%r10), %xmm0          # vs u_C
        jae     .Lflat_done
        movsd   .LC075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        movsd   .LC075(%rip), %xmm7
        subsd   .LC025(%rip), %xmm7
        divsd   %xmm7, %xmm6
        minsd   .LONE(%rip), %xmm6
        maxsd   %xmm5, %xmm6
        movapd  %xmm6, %xmm15
.Lflat_done:
        movsd   .LONE(%rip), %xmm14
        subsd   %xmm15, %xmm14          # 1-f

        # ---------------- reconstruction, 7 variables ----------------
        xorl    %r9d, %r9d
.Lvar:
        leaq    (%r10,%r9,8), %r11
        movsd   -112(%r11), %xmm0       # qm2
        movsd   -56(%r11), %xmm1        # qm1
        movsd   (%r11), %xmm2           # q0
        movsd   56(%r11), %xmm3         # q1
        movsd   112(%r11), %xmm4        # q2

        # beta1
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC1312(%rip), %xmm5
        movsd   .LFOUR(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movsd   .LTHREE(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm5            # beta1

        # beta2
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm6            # beta2

        # beta3
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC1312(%rip), %xmm7
        movsd   .LTHREE(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   .LFOUR(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm7            # beta3

        # tau5
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LABS(%rip), %xmm8

        # r_k = 1 + tau5/(beta_k + 1e-36)
        addsd   .LEPS36(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .LONE(%rip), %xmm9
        movapd  %xmm9, %xmm5
        addsd   .LEPS36(%rip), %xmm6
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   .LONE(%rip), %xmm9
        movapd  %xmm9, %xmm6
        addsd   .LEPS36(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        addsd   .LONE(%rip), %xmm9
        movapd  %xmm9, %xmm7

        # ---- plus state ----
        movsd   .LG01(%rip), %xmm8
        mulsd   %xmm5, %xmm8
        movsd   .LG06(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   .LG03(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        # P1
        movsd   .LC13(%rip), %xmm11
        mulsd   %xmm0, %xmm11
        movsd   .LC76(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        subsd   %xmm12, %xmm11
        movsd   .LC116(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm8
        # P2
        movsd   .LC56(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .LC16(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        subsd   %xmm12, %xmm11
        movsd   .LC13(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm9
        # P3
        movsd   .LC13(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .LC56(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LC16(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        subsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        mulsd   %xmm15, %xmm8
        movapd  %xmm14, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm8, %xmm13           # q+

        # ---- minus state ----
        movsd   .LG03(%rip), %xmm8
        mulsd   %xmm5, %xmm8
        movsd   .LG06(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   .LG01(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        # M1
        movsd   .LC56(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .LC16(%rip), %xmm12
        mulsd   %xmm0, %xmm12
        subsd   %xmm12, %xmm11
        movsd   .LC13(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm8
        # M2
        movsd   .LC13(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .LC56(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LC16(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        subsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm9
        # M3
        movsd   .LC116(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .LC76(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        subsd   %xmm12, %xmm11
        movsd   .LC13(%rip), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        mulsd   %xmm15, %xmm8
        movapd  %xmm14, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8            # q-

        # monotonicity clamp
        movapd  %xmm13, %xmm9
        subsd   %xmm2, %xmm9
        movapd  %xmm2, %xmm10
        subsd   %xmm8, %xmm10
        mulsd   %xmm10, %xmm9
        xorpd   %xmm10, %xmm10
        ucomisd %xmm9, %xmm10           # 0 vs prod
        jb      .Lkeep
        movapd  %xmm2, %xmm13
        movapd  %xmm2, %xmm8
.Lkeep:
        movsd   %xmm13, CURP(%rsp,%r9,8)
        movsd   %xmm8, CURM(%rsp,%r9,8)
        incq    %r9
        cmpq    $7, %r9
        jne     .Lvar

        # ---------------- face f = C ----------------
        testq   %rbp, %rbp
        js      .Lnoface

        # left state from PREV (clamped)
        movsd   PREV(%rsp), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, LS(%rsp)
        movsd   PREV+8(%rsp), %xmm0
        movsd   %xmm0, LS+8(%rsp)
        movsd   PREV+16(%rsp), %xmm0
        movsd   %xmm0, LS+16(%rsp)
        movsd   PREV+24(%rsp), %xmm0
        movsd   %xmm0, LS+24(%rsp)
        movsd   PREV+32(%rsp), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, LS+32(%rsp)
        movsd   PREV+40(%rsp), %xmm0
        movsd   %xmm0, LS+40(%rsp)
        movsd   PREV+48(%rsp), %xmm0
        movsd   %xmm0, LS+48(%rsp)
        # right state from CURM (clamped)
        movsd   CURM(%rsp), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, RS(%rsp)
        movsd   CURM+8(%rsp), %xmm0
        movsd   %xmm0, RS+8(%rsp)
        movsd   CURM+16(%rsp), %xmm0
        movsd   %xmm0, RS+16(%rsp)
        movsd   CURM+24(%rsp), %xmm0
        movsd   %xmm0, RS+24(%rsp)
        movsd   CURM+32(%rsp), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, RS+32(%rsp)
        movsd   CURM+40(%rsp), %xmm0
        movsd   %xmm0, RS+40(%rsp)
        movsd   CURM+48(%rsp), %xmm0
        movsd   %xmm0, RS+48(%rsp)

        # tiny check
        movsd   TINY(%rsp), %xmm15
        ucomisd LS(%rsp), %xmm15
        ja      .Lzero
        ucomisd LS+32(%rsp), %xmm15
        ja      .Lzero
        ucomisd RS(%rsp), %xmm15
        ja      .Lzero
        ucomisd RS+32(%rsp), %xmm15
        ja      .Lzero

        # per-side quantities: c, E, F, U
        leaq    LS(%rsp), %rax
        leaq    LS+352(%rsp), %r9
.Lside:
        movsd   0(%rax), %xmm0
        movsd   8(%rax), %xmm1
        movsd   16(%rax), %xmm2
        movsd   24(%rax), %xmm3
        movsd   32(%rax), %xmm4
        movsd   40(%rax), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 168(%rax)        # c
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LHALF(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   48(%rax), %xmm7         # E
        movsd   %xmm7, 56(%rax)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8            # rho*u
        movsd   %xmm8, 88(%rax)         # F0
        movsd   %xmm8, 136(%rax)        # U1
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 96(%rax)         # F1
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 104(%rax)        # F2
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 112(%rax)        # F3
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 120(%rax)        # F4
        movsd   %xmm0, 128(%rax)        # U0
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 144(%rax)        # U2
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 152(%rax)        # U3
        movsd   %xmm7, 160(%rax)        # U4
        addq    $176, %rax
        cmpq    %r9, %rax
        jne     .Lside

        # wave speeds
        movsd   LS+8(%rsp), %xmm1       # uL
        movsd   RS+8(%rsp), %xmm7       # uR
        movsd   LS+168(%rsp), %xmm2     # cL
        movsd   RS+168(%rsp), %xmm3     # cR
        movapd  %xmm1, %xmm4
        subsd   %xmm2, %xmm4
        movapd  %xmm7, %xmm5
        subsd   %xmm3, %xmm5
        minsd   %xmm5, %xmm4            # SL
        movapd  %xmm1, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm7, %xmm6
        addsd   %xmm3, %xmm6
        maxsd   %xmm6, %xmm5            # SR
        movsd   %xmm4, LS+64(%rsp)
        movsd   %xmm5, RS+64(%rsp)
        movapd  %xmm4, %xmm8
        subsd   %xmm1, %xmm8            # NL
        movsd   %xmm8, LS+72(%rsp)
        movapd  %xmm5, %xmm9
        subsd   %xmm7, %xmm9            # NR
        movsd   %xmm9, RS+72(%rsp)
        # q*
        movsd   RS+136(%rsp), %xmm10
        mulsd   %xmm9, %xmm10
        movsd   LS+136(%rsp), %xmm11
        mulsd   %xmm8, %xmm11
        subsd   %xmm11, %xmm10
        addsd   LS+32(%rsp), %xmm10
        subsd   RS+32(%rsp), %xmm10
        movsd   RS(%rsp), %xmm11
        mulsd   %xmm9, %xmm11
        movsd   LS(%rsp), %xmm12
        mulsd   %xmm8, %xmm12
        subsd   %xmm12, %xmm11
        divsd   %xmm11, %xmm10          # q*
        movsd   %xmm10, QS(%rsp)
        movapd  %xmm4, %xmm11
        subsd   %xmm10, %xmm11
        movsd   %xmm11, LS+80(%rsp)     # DL
        movapd  %xmm5, %xmm11
        subsd   %xmm10, %xmm11
        movsd   %xmm11, RS+80(%rsp)     # DR
        # p*
        movsd   LS(%rsp), %xmm11
        mulsd   %xmm8, %xmm11
        movapd  %xmm10, %xmm12
        subsd   %xmm1, %xmm12
        mulsd   %xmm12, %xmm11
        addsd   LS+32(%rsp), %xmm11
        movsd   %xmm11, PS(%rsp)

        xorpd   %xmm15, %xmm15
        testq   %r15, %r15
        jz      .Lhllc
        movq    (%r14,%rbp,8), %rax
        orq     8(%r14,%rbp,8), %rax
        jz      .Lhllc

        # ---- HLL ----
        ucomisd %xmm15, %xmm4           # SL > 0 ?
        ja      .LuseL
        ucomisd %xmm5, %xmm15           # 0 > SR ?
        ja      .LuseR
        movapd  %xmm5, %xmm10           # SR
        movapd  %xmm4, %xmm11           # SL
        movapd  %xmm5, %xmm12
        subsd   %xmm4, %xmm12           # SR-SL
        movapd  %xmm5, %xmm13
        mulsd   %xmm4, %xmm13           # SR*SL
        xorl    %r9d, %r9d
.Lhllk:
        movsd   LS+88(%rsp,%r9,8), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   RS+88(%rsp,%r9,8), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   RS+128(%rsp,%r9,8), %xmm1
        subsd   LS+128(%rsp,%r9,8), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, OUT(%rsp,%r9,8)
        incq    %r9
        cmpq    $5, %r9
        jne     .Lhllk
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        ucomisd %xmm15, %xmm4           # SL >= 0
        jae     .LuseL
        ucomisd %xmm15, %xmm10          # q* >= 0
        jae     .LstarL
        ucomisd %xmm15, %xmm5           # SR >= 0
        jae     .LstarR
        jmp     .LuseR

.LuseL:
        leaq    LS(%rsp), %rax
        jmp     .Lcopy
.LuseR:
        leaq    RS(%rsp), %rax
.Lcopy:
        movupd  88(%rax), %xmm0
        movupd  %xmm0, OUT(%rsp)
        movupd  104(%rax), %xmm0
        movupd  %xmm0, OUT+16(%rsp)
        movsd   120(%rax), %xmm0
        movsd   %xmm0, OUT+32(%rsp)
        jmp     .Lvisc

.LstarL:
        leaq    LS(%rsp), %rax
        jmp     .Lstar
.LstarR:
        leaq    RS(%rsp), %rax
.Lstar:
        movsd   64(%rax), %xmm10        # S
        movsd   72(%rax), %xmm11        # N
        movsd   80(%rax), %xmm12        # D
        movsd   QS(%rsp), %xmm13        # q*
        movsd   0(%rax), %xmm0
        mulsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0           # U*0
        movapd  %xmm0, %xmm1
        mulsd   %xmm13, %xmm1           # U*1
        movsd   144(%rax), %xmm2
        mulsd   %xmm11, %xmm2
        divsd   %xmm12, %xmm2           # U*2
        movsd   152(%rax), %xmm3
        mulsd   %xmm11, %xmm3
        divsd   %xmm12, %xmm3           # U*3
        movsd   56(%rax), %xmm4
        mulsd   %xmm11, %xmm4
        movsd   PS(%rsp), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   %xmm5, %xmm4
        movsd   32(%rax), %xmm5
        mulsd   8(%rax), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm12, %xmm4           # U*4

        subsd   128(%rax), %xmm0
        mulsd   %xmm10, %xmm0
        addsd   88(%rax), %xmm0
        movsd   %xmm0, OUT(%rsp)
        subsd   136(%rax), %xmm1
        mulsd   %xmm10, %xmm1
        addsd   96(%rax), %xmm1
        movsd   %xmm1, OUT+8(%rsp)
        subsd   144(%rax), %xmm2
        mulsd   %xmm10, %xmm2
        addsd   104(%rax), %xmm2
        movsd   %xmm2, OUT+16(%rsp)
        subsd   152(%rax), %xmm3
        mulsd   %xmm10, %xmm3
        addsd   112(%rax), %xmm3
        movsd   %xmm3, OUT+24(%rsp)
        subsd   160(%rax), %xmm4
        mulsd   %xmm10, %xmm4
        addsd   120(%rax), %xmm4
        movsd   %xmm4, OUT+32(%rsp)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, OUT(%rsp)
        movsd   %xmm0, OUT+8(%rsp)
        movsd   %xmm0, OUT+16(%rsp)
        movsd   %xmm0, OUT+24(%rsp)
        movsd   %xmm0, OUT+32(%rsp)

        # ---- artificial viscosity: A = cell at r10-56, B = cell at r10 ----
.Lvisc:
        movsd   -48(%r10), %xmm0        # uA
        subsd   8(%r10), %xmm0          # - uB
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   CVISC(%rsp), %xmm0      # nu
        movsd   -56(%r10), %xmm1        # rhoA
        movsd   (%r10), %xmm2           # rhoB
        # mass
        movapd  %xmm1, %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   OUT(%rsp), %xmm3
        movsd   %xmm3, (%rbx)
        # x-momentum
        movapd  %xmm1, %xmm3
        mulsd   -48(%r10), %xmm3
        movapd  %xmm2, %xmm4
        mulsd   8(%r10), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   OUT+8(%rsp), %xmm3
        movsd   %xmm3, 8(%rbx)
        # y-momentum
        movapd  %xmm1, %xmm3
        mulsd   -40(%r10), %xmm3
        movapd  %xmm2, %xmm4
        mulsd   16(%r10), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   OUT+16(%rsp), %xmm3
        movsd   %xmm3, 16(%rbx)
        # z-momentum
        movapd  %xmm1, %xmm3
        mulsd   -32(%r10), %xmm3
        movapd  %xmm2, %xmm4
        mulsd   24(%r10), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   OUT+24(%rsp), %xmm3
        movsd   %xmm3, 24(%rbx)
        # energy
        movsd   -48(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   -40(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   -32(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   .LHALF(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   %xmm5, %xmm6
        addsd   -8(%r10), %xmm6         # EA
        movsd   8(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   16(%r10), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm5
        movsd   24(%r10), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm5
        movsd   .LHALF(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        mulsd   %xmm5, %xmm7
        addsd   48(%r10), %xmm7         # EB
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   OUT+32(%rsp), %xmm6
        movsd   %xmm6, 32(%rbx)

        addq    $40, %rbx

.Lnoface:
        movupd  CURP(%rsp), %xmm0
        movupd  %xmm0, PREV(%rsp)
        movupd  CURP+16(%rsp), %xmm0
        movupd  %xmm0, PREV+16(%rsp)
        movupd  CURP+32(%rsp), %xmm0
        movupd  %xmm0, PREV+32(%rsp)
        movsd   CURP+48(%rsp), %xmm0
        movsd   %xmm0, PREV+48(%rsp)

        addq    $56, %r10
        incq    %rbp
        cmpq    %r12, %rbp
        jle     .Lcell

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
.LABS:   .quad  0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:   .double 1.0
.LHALF:  .double 0.5
.LTHREE: .double 3.0
.LFOUR:  .double 4.0
.LETA:   .double 1e-99
.LEPS36: .double 1e-36
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC025:  .double 0.25
.LG01:   .quad  0x3FB999999999999A      # 0.1
.LG06:   .quad  0x3FE3333333333333      # 0.6
.LG03:   .quad  0x3FD3333333333333      # 0.3
.LC13:   .quad  0x3FD5555555555555      # 1/3
.LC16:   .quad  0x3FC5555555555555      # 1/6
.LC56:   .quad  0x3FEAAAAAAAAAAAAB      # 5/6
.LC76:   .quad  0x3FF2AAAAAAAAAAAB      # 7/6
.LC116:  .quad  0x3FFD555555555555      # 11/6
.LC1312: .quad  0x3FF1555555555555      # 13/12

        .section .note.GNU-stack,"",@progbits
