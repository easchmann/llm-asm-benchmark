# spark_faceflux - x86-64 SysV, GNU as, AT&T syntax
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)
#
# Stack frame (offsets from %rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 56 hybrid
#   96  prevplus[7]  (V_L)
#   160 curplus[7]
#   224 curminus[7]  (V_R)
#   288 UL[5], 328 UR[5], 368 FL[5], 408 FR[5], 448 F[5]
#   488 SL, 496 SR, 504 qstar, 512 pstar
#   560 13/12, 568 1/3, 576 7/6, 584 11/6, 592 1/6, 600 5/6, 608 (0.85-0.75), 616 -1/6

        .text

# U and F of one side: %rax -> state (7 doubles), %r9 -> U[5], %r10 -> F[5]
.macro UF
        movsd   0(%rax), %xmm0
        movsd   8(%rax), %xmm1
        movsd   16(%rax), %xmm2
        movsd   24(%rax), %xmm3
        movapd  %xmm1, %xmm4
        mulsd   %xmm1, %xmm4
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        movsd   .LHALF(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   %xmm4, %xmm5
        addsd   48(%rax), %xmm5          # E
        movsd   %xmm0, 0(%r9)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6             # rho u
        movsd   %xmm6, 8(%r9)
        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 16(%r9)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 24(%r9)
        movsd   %xmm5, 32(%r9)
        movsd   %xmm6, 0(%r10)
        movapd  %xmm6, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   32(%rax), %xmm9
        movsd   %xmm9, 8(%r10)
        movapd  %xmm6, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 16(%r10)
        movapd  %xmm6, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 24(%r10)
        movapd  %xmm5, %xmm9
        addsd   32(%rax), %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 32(%r10)
.endm

# total energy of a cell at \base into \dst (clobbers xmm6, xmm7)
.macro EN base, dst
        movsd   8(\base), %xmm6
        mulsd   %xmm6, %xmm6
        movsd   16(\base), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(\base), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LHALF(%rip), \dst
        mulsd   0(\base), \dst
        mulsd   %xmm6, \dst
        addsd   48(\base), \dst
.endm

        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $648, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rcx, 56(%rsp)
        movq    %rdi, %r13              # n
        movq    %rdx, %rbx              # shock
        movq    %r8, %r14               # flux out pointer
        leaq    168(%rsi), %r12         # cell -1
        movq    $-1, %r15               # C

        # constants
        movsd   .LK13(%rip), %xmm0
        divsd   .LK12(%rip), %xmm0
        movsd   %xmm0, 560(%rsp)
        movsd   .LONE(%rip), %xmm0
        divsd   .LK3(%rip), %xmm0
        movsd   %xmm0, 568(%rsp)
        movsd   .LK7(%rip), %xmm0
        divsd   .LK6(%rip), %xmm0
        movsd   %xmm0, 576(%rsp)
        movsd   .LK11(%rip), %xmm0
        divsd   .LK6(%rip), %xmm0
        movsd   %xmm0, 584(%rsp)
        movsd   .LONE(%rip), %xmm0
        divsd   .LK6(%rip), %xmm0
        movsd   %xmm0, 592(%rsp)
        movsd   .LK5(%rip), %xmm0
        divsd   .LK6(%rip), %xmm0
        movsd   %xmm0, 600(%rsp)
        movsd   .LK085(%rip), %xmm0
        subsd   .LK075(%rip), %xmm0
        movsd   %xmm0, 608(%rsp)
        movsd   .LKM1(%rip), %xmm0
        divsd   .LK6(%rip), %xmm0
        movsd   %xmm0, 616(%rsp)

.Lcell:
        # ---------------- flattening ----------------
        movsd   .LONE(%rip), %xmm15
        leaq    -56(%r12), %rax
        movl    $3, %ecx
.Lflat:
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   .LABSMASK(%rip), %xmm0          # dp
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   .LABSMASK(%rip), %xmm1
        maxsd   .LETA(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    # b
        movsd   .LK085(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   608(%rsp), %xmm3
        minsd   .LONE(%rip), %xmm3
        xorpd   %xmm4, %xmm4
        maxsd   %xmm4, %xmm3                    # a
        movsd   64(%rax), %xmm4
        ucomisd -48(%rax), %xmm4
        jae     .Lft_one
        movsd   40(%rax), %xmm5
        mulsd   32(%rax), %xmm5
        movapd  %xmm0, %xmm6
        divsd   %xmm5, %xmm6                    # Z
        movsd   .LK075(%rip), %xmm7
        subsd   %xmm6, %xmm7
        divsd   .LHALF(%rip), %xmm7
        minsd   .LONE(%rip), %xmm7
        maxsd   %xmm3, %xmm7
        minsd   %xmm7, %xmm15
.Lft_one:
        addq    $56, %rax
        decl    %ecx
        jnz     .Lflat

        # ---------------- reconstruction ----------------
        xorl    %r11d, %r11d
.Lvar:
        leaq    (%r12,%r11,8), %rax
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   (%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4

        # beta1
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm2, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   560(%rsp), %xmm9
        movapd  %xmm1, %xmm10
        mulsd   .LK4(%rip), %xmm10
        movapd  %xmm0, %xmm11
        subsd   %xmm10, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   .LK3(%rip), %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .LK025(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm5
        # beta2
        movapd  %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm1, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   560(%rsp), %xmm9
        movapd  %xmm1, %xmm11
        subsd   %xmm3, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .LK025(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm6
        # beta3
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movapd  %xmm2, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   560(%rsp), %xmm9
        movapd  %xmm2, %xmm11
        mulsd   .LK3(%rip), %xmm11
        movapd  %xmm3, %xmm10
        mulsd   .LK4(%rip), %xmm10
        subsd   %xmm10, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .LK025(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm7
        # tau5
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LABSMASK(%rip), %xmm8
        # r_k = 1 + tau/(beta_k + 1e-36)
        movapd  %xmm5, %xmm9
        addsd   .LEPS36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LONE(%rip), %xmm10
        movapd  %xmm10, %xmm5
        movapd  %xmm6, %xmm9
        addsd   .LEPS36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LONE(%rip), %xmm10
        movapd  %xmm10, %xmm6
        movapd  %xmm7, %xmm9
        addsd   .LEPS36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LONE(%rip), %xmm10
        movapd  %xmm10, %xmm7

        # plus weights
        movsd   .LK01(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   .LK06(%rip), %xmm10
        mulsd   %xmm6, %xmm10
        movsd   .LK03(%rip), %xmm11
        mulsd   %xmm7, %xmm11
        movapd  %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        divsd   %xmm12, %xmm9
        divsd   %xmm12, %xmm10
        divsd   %xmm12, %xmm11
        # P1
        movsd   568(%rsp), %xmm13
        mulsd   %xmm0, %xmm13
        movsd   576(%rsp), %xmm14
        mulsd   %xmm1, %xmm14
        subsd   %xmm14, %xmm13
        movsd   584(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm9, %xmm13
        movapd  %xmm13, %xmm8
        # P2
        movsd   616(%rsp), %xmm13
        mulsd   %xmm1, %xmm13
        movsd   600(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        movsd   568(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm8
        # P3
        movsd   568(%rsp), %xmm13
        mulsd   %xmm2, %xmm13
        movsd   600(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        movsd   592(%rsp), %xmm14
        mulsd   %xmm4, %xmm14
        subsd   %xmm14, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm8
        # qp
        mulsd   %xmm15, %xmm8
        movsd   .LONE(%rip), %xmm13
        subsd   %xmm15, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm8

        # minus weights
        movsd   .LK03(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   .LK06(%rip), %xmm10
        mulsd   %xmm6, %xmm10
        movsd   .LK01(%rip), %xmm11
        mulsd   %xmm7, %xmm11
        movapd  %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        divsd   %xmm12, %xmm9
        divsd   %xmm12, %xmm10
        divsd   %xmm12, %xmm11
        # M1
        movsd   616(%rsp), %xmm13
        mulsd   %xmm0, %xmm13
        movsd   600(%rsp), %xmm14
        mulsd   %xmm1, %xmm14
        addsd   %xmm14, %xmm13
        movsd   568(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm9, %xmm13
        movapd  %xmm13, %xmm12
        # M2
        movsd   568(%rsp), %xmm13
        mulsd   %xmm1, %xmm13
        movsd   600(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        movsd   592(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        subsd   %xmm14, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm12
        # M3
        movsd   584(%rsp), %xmm13
        mulsd   %xmm2, %xmm13
        movsd   576(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        subsd   %xmm14, %xmm13
        movsd   568(%rsp), %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm12
        # qm
        mulsd   %xmm15, %xmm12
        movsd   .LONE(%rip), %xmm13
        subsd   %xmm15, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12

        # monotonicity check
        movapd  %xmm8, %xmm13
        subsd   %xmm2, %xmm13
        movapd  %xmm2, %xmm14
        subsd   %xmm12, %xmm14
        mulsd   %xmm14, %xmm13
        xorpd   %xmm14, %xmm14
        ucomisd %xmm13, %xmm14
        jb      .Lkeep
        movapd  %xmm2, %xmm8
        movapd  %xmm2, %xmm12
.Lkeep:
        movsd   %xmm8, 160(%rsp,%r11,8)
        movsd   %xmm12, 224(%rsp,%r11,8)
        incq    %r11
        cmpq    $7, %r11
        jne     .Lvar

        # ---------------- face f = C ----------------
        testq   %r15, %r15
        js      .Lafterface

        movsd   8(%rsp), %xmm0
        movsd   16(%rsp), %xmm1
        movsd   96(%rsp), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, 96(%rsp)
        movsd   224(%rsp), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, 224(%rsp)
        movsd   128(%rsp), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 128(%rsp)
        movsd   256(%rsp), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 256(%rsp)

        # tiny check
        movsd   0(%rsp), %xmm7
        xorpd   %xmm6, %xmm6
        movsd   96(%rsp), %xmm1
        ucomisd %xmm6, %xmm1
        jbe     .Ltc1
        ucomisd %xmm1, %xmm7
        ja      .Lzero
.Ltc1:
        movsd   128(%rsp), %xmm1
        ucomisd %xmm6, %xmm1
        jbe     .Ltc2
        ucomisd %xmm1, %xmm7
        ja      .Lzero
.Ltc2:
        movsd   224(%rsp), %xmm1
        ucomisd %xmm6, %xmm1
        jbe     .Ltc3
        ucomisd %xmm1, %xmm7
        ja      .Lzero
.Ltc3:
        movsd   256(%rsp), %xmm1
        ucomisd %xmm6, %xmm1
        jbe     .Ltc4
        ucomisd %xmm1, %xmm7
        ja      .Lzero
.Ltc4:
        # sound speeds
        movsd   136(%rsp), %xmm0
        mulsd   128(%rsp), %xmm0
        divsd   96(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   264(%rsp), %xmm1
        mulsd   256(%rsp), %xmm1
        divsd   224(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   104(%rsp), %xmm2
        movsd   232(%rsp), %xmm3
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movapd  %xmm2, %xmm5
        addsd   %xmm0, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm1, %xmm6
        maxsd   %xmm6, %xmm5
        movsd   %xmm4, 488(%rsp)
        movsd   %xmm5, 496(%rsp)

        leaq    96(%rsp), %rax
        leaq    288(%rsp), %r9
        leaq    368(%rsp), %r10
        UF
        leaq    224(%rsp), %rax
        leaq    328(%rsp), %r9
        leaq    408(%rsp), %r10
        UF

        movsd   488(%rsp), %xmm4
        movsd   496(%rsp), %xmm5
        movapd  %xmm4, %xmm6
        subsd   104(%rsp), %xmm6         # NL
        movapd  %xmm5, %xmm7
        subsd   232(%rsp), %xmm7         # NR
        movsd   224(%rsp), %xmm8
        mulsd   232(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        movsd   96(%rsp), %xmm9
        mulsd   104(%rsp), %xmm9
        mulsd   %xmm6, %xmm9
        subsd   %xmm9, %xmm8
        addsd   128(%rsp), %xmm8
        subsd   256(%rsp), %xmm8
        movsd   224(%rsp), %xmm9
        mulsd   %xmm7, %xmm9
        movsd   96(%rsp), %xmm10
        mulsd   %xmm6, %xmm10
        subsd   %xmm10, %xmm9
        divsd   %xmm9, %xmm8             # q*
        movsd   %xmm8, 504(%rsp)
        movsd   96(%rsp), %xmm9
        mulsd   %xmm6, %xmm9
        movapd  %xmm8, %xmm10
        subsd   104(%rsp), %xmm10
        mulsd   %xmm10, %xmm9
        addsd   128(%rsp), %xmm9         # p*
        movsd   %xmm9, 512(%rsp)

        cmpq    $0, 56(%rsp)
        je      .Lhllc
        cmpq    $0, (%rbx,%r15,8)
        jne     .Lhll
        cmpq    $0, 8(%rbx,%r15,8)
        jne     .Lhll

.Lhllc:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm4
        jae     .Lcopy_FL
        ucomisd %xmm0, %xmm8
        jae     .Lstar_L
        ucomisd %xmm0, %xmm5
        jae     .Lstar_R
        jmp     .Lcopy_FR

.Lstar_L:
        leaq    96(%rsp), %rax
        leaq    288(%rsp), %r9
        leaq    368(%rsp), %r10
        movapd  %xmm4, %xmm13
        jmp     .Lstar
.Lstar_R:
        leaq    224(%rsp), %rax
        leaq    328(%rsp), %r9
        leaq    408(%rsp), %r10
        movapd  %xmm5, %xmm13
.Lstar:
        movsd   504(%rsp), %xmm8         # q*
        movsd   512(%rsp), %xmm9         # p*
        movapd  %xmm13, %xmm10
        subsd   8(%rax), %xmm10          # N
        movapd  %xmm13, %xmm11
        subsd   %xmm8, %xmm11            # D
        movsd   0(%rax), %xmm0
        mulsd   %xmm10, %xmm0
        divsd   %xmm11, %xmm0
        movapd  %xmm0, %xmm1
        mulsd   %xmm8, %xmm1
        movsd   0(%rax), %xmm2
        mulsd   16(%rax), %xmm2
        mulsd   %xmm10, %xmm2
        divsd   %xmm11, %xmm2
        movsd   0(%rax), %xmm3
        mulsd   24(%rax), %xmm3
        mulsd   %xmm10, %xmm3
        divsd   %xmm11, %xmm3
        movsd   32(%r9), %xmm4
        mulsd   %xmm10, %xmm4
        movapd  %xmm9, %xmm5
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm4
        movsd   32(%rax), %xmm5
        mulsd   8(%rax), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm11, %xmm4

        subsd   0(%r9), %xmm0
        mulsd   %xmm13, %xmm0
        addsd   0(%r10), %xmm0
        movsd   %xmm0, 448(%rsp)
        subsd   8(%r9), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   8(%r10), %xmm1
        movsd   %xmm1, 456(%rsp)
        subsd   16(%r9), %xmm2
        mulsd   %xmm13, %xmm2
        addsd   16(%r10), %xmm2
        movsd   %xmm2, 464(%rsp)
        subsd   24(%r9), %xmm3
        mulsd   %xmm13, %xmm3
        addsd   24(%r10), %xmm3
        movsd   %xmm3, 472(%rsp)
        subsd   32(%r9), %xmm4
        mulsd   %xmm13, %xmm4
        addsd   32(%r10), %xmm4
        movsd   %xmm4, 480(%rsp)
        jmp     .Lvisc

.Lhll:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm4
        ja      .Lcopy_FL
        ucomisd %xmm5, %xmm0
        ja      .Lcopy_FR
        movapd  %xmm5, %xmm6
        subsd   %xmm4, %xmm6
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        xorl    %eax, %eax
.Lhll_loop:
        movsd   368(%rsp,%rax,8), %xmm1
        mulsd   %xmm5, %xmm1
        movsd   408(%rsp,%rax,8), %xmm2
        mulsd   %xmm4, %xmm2
        subsd   %xmm2, %xmm1
        movsd   328(%rsp,%rax,8), %xmm3
        subsd   288(%rsp,%rax,8), %xmm3
        mulsd   %xmm7, %xmm3
        addsd   %xmm3, %xmm1
        divsd   %xmm6, %xmm1
        movsd   %xmm1, 448(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jne     .Lhll_loop
        jmp     .Lvisc

.Lcopy_FL:
        leaq    368(%rsp), %rax
        jmp     .Lcopy5
.Lcopy_FR:
        leaq    408(%rsp), %rax
.Lcopy5:
        movq    0(%rax), %rcx
        movq    %rcx, 448(%rsp)
        movq    8(%rax), %rcx
        movq    %rcx, 456(%rsp)
        movq    16(%rax), %rcx
        movq    %rcx, 464(%rsp)
        movq    24(%rax), %rcx
        movq    %rcx, 472(%rsp)
        movq    32(%rax), %rcx
        movq    %rcx, 480(%rsp)
        jmp     .Lvisc

.Lzero:
        xorl    %ecx, %ecx
        movq    %rcx, 448(%rsp)
        movq    %rcx, 456(%rsp)
        movq    %rcx, 464(%rsp)
        movq    %rcx, 472(%rsp)
        movq    %rcx, 480(%rsp)

.Lvisc:
        leaq    -56(%r12), %rax          # cell A
        movsd   8(%rax), %xmm0
        subsd   8(%r12), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        movsd   24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1             # nu
        EN      %rax, %xmm2
        EN      %r12, %xmm3

        movsd   0(%rax), %xmm4
        subsd   0(%r12), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   448(%rsp), %xmm4
        movsd   %xmm4, 0(%r14)

        movsd   0(%rax), %xmm4
        mulsd   8(%rax), %xmm4
        movsd   0(%r12), %xmm5
        mulsd   8(%r12), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   456(%rsp), %xmm4
        movsd   %xmm4, 8(%r14)

        movsd   0(%rax), %xmm4
        mulsd   16(%rax), %xmm4
        movsd   0(%r12), %xmm5
        mulsd   16(%r12), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   464(%rsp), %xmm4
        movsd   %xmm4, 16(%r14)

        movsd   0(%rax), %xmm4
        mulsd   24(%rax), %xmm4
        movsd   0(%r12), %xmm5
        mulsd   24(%r12), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   472(%rsp), %xmm4
        movsd   %xmm4, 24(%r14)

        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   480(%rsp), %xmm4
        movsd   %xmm4, 32(%r14)

        addq    $40, %r14

.Lafterface:
        movq    160(%rsp), %rax
        movq    %rax, 96(%rsp)
        movq    168(%rsp), %rax
        movq    %rax, 104(%rsp)
        movq    176(%rsp), %rax
        movq    %rax, 112(%rsp)
        movq    184(%rsp), %rax
        movq    %rax, 120(%rsp)
        movq    192(%rsp), %rax
        movq    %rax, 128(%rsp)
        movq    200(%rsp), %rax
        movq    %rax, 136(%rsp)
        movq    208(%rsp), %rax
        movq    %rax, 144(%rsp)

        incq    %r15
        addq    $56, %r12
        cmpq    %r13, %r15
        jle     .Lcell

        addq    $648, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  16
.LABSMASK:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:   .double 1.0
.LHALF:  .double 0.5
.LETA:   .double 1e-99
.LEPS36: .double 1e-36
.LK085:  .double 0.85
.LK075:  .double 0.75
.LK01:   .double 0.1
.LK06:   .double 0.6
.LK03:   .double 0.3
.LK025:  .double 0.25
.LK3:    .double 3.0
.LK4:    .double 4.0
.LK5:    .double 5.0
.LK6:    .double 6.0
.LK7:    .double 7.0
.LK11:   .double 11.0
.LK12:   .double 12.0
.LK13:   .double 13.0
.LKM1:   .double -1.0

        .section .note.GNU-stack,"",@progbits
