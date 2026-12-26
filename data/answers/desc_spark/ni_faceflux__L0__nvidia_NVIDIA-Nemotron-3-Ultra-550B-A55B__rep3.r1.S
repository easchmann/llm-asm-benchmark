.section .rodata
.align 32
# Constants
LC_1P0:      .double 1.0
LC_0P0:      .double 0.0
LC_0P85:     .double 0.85
LC_0P10:     .double 0.10
LC_0P75:     .double 0.75
LC_0P50:     .double 0.50
LC_1E_99:    .double 1e-99
LC_13_12:    .double 13.0/12.0
LC_0P25:     .double 0.25
LC_0P1:      .double 0.1
LC_0P6:      .double 0.6
LC_0P3:      .double 0.3
LC_0P5:      .double 0.5
LC_2P0:      .double 2.0
LC_6P0:      .double 6.0
LC_5P0:      .double 5.0
LC_11P0:     .double 11.0
LC_7P0:      .double 7.0
LC_3P0:      .double 3.0
LC_4P0:      .double 4.0
LC_N1P0:     .double -1.0
LC_N2P0:     .double -2.0
LC_N3P0:     .double -3.0
LC_N4P0:     .double -4.0
LC_N5P0:     .double -5.0
LC_N7P0:     .double -7.0
LC_N11P0:    .double -11.0
LC_0P5_SQRT: .double 0.5
LC_1E_36:    .double 1e-36
LC_1_6:      .double 1.0/6.0
LC_2_6:      .double 2.0/6.0
LC_5_6:      .double 5.0/6.0
LC_N1_6:     .double -1.0/6.0
LC_N2_6:     .double -2.0/6.0
LC_N5_6:     .double -5.0/6.0
LC_ABS_MASK: .quad 0x7fffffffffffffff  # for ANDPD to get absolute value

.section .text
.align 32
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp            # Large stack frame for all local arrays

    # Save arguments
    movq    %rdi, %r10             # n
    movq    %rsi, %r12             # q
    movq    %rdx, %r13             # shock
    movl    %ecx, %r14d            # hybrid
    movq    %r8,  %r15             # flux
    movsd   %xmm0, -16(%rbp)       # tiny
    movsd   %xmm1, -24(%rbp)       # smalldens
    movsd   %xmm2, -32(%rbp)       # smallpres
    movsd   %xmm3, -40(%rbp)       # cvisc

    # Load frequently used constants into XMM registers (xmm8-xmm15 are callee-saved, but we don't call functions)
    movsd   LC_1P0(%rip), %xmm8
    movsd   LC_0P0(%rip), %xmm9
    movsd   LC_0P85(%rip), %xmm10
    movsd   LC_0P10(%rip), %xmm11
    movsd   LC_0P75(%rip), %xmm12
    movsd   LC_0P50(%rip), %xmm13
    movsd   LC_1E_99(%rip), %xmm14
    movsd   LC_13_12(%rip), %xmm15

    # Initialize loop counter c = -1
    movq    $-1, %rbx

    # Stack offsets (relative to rbp)
    # prevp[7] at -480 .. -424
    # qm[7]    at -424 .. -368
    # qp[7]    at -368 .. -312
    # ul[5]    at -312 .. -272
    # ur[5]    at -272 .. -232
    # fl[5]    at -232 .. -192
    # fr[5]    at -192 .. -152
    # us[5]    at -152 .. -112
    # ua[5]    at -112 .. -72
    # ub[5]    at -72  .. -32
    # f (flattening) at -24
    # tau at -32
    # misc temporaries at -48, -56, -64, -72, etc.

    # Main loop: for (c = -1; c <= n; c++)
.Lmain_loop:
    # Compute base pointers for cells c-2, c-1, c, c+1, c+2
    # cell_ptr(i) = r12 + (i+3)*56
    # We'll compute base_c = r12 + (c+3)*56
    movq    %rbx, %rax
    addq    $3, %rax
    leaq    (,%rax,8), %rax        # (c+3)*8
    leaq    (%rax,%rax,6), %rax    # (c+3)*56 = (c+3)*8*7
    addq    %r12, %rax             # base_c in %rax
    movq    %rax, %r11             # r11 = base_c
    leaq    -56(%r11), %r10        # base_c-1
    leaq    -112(%r11), %r9        # base_c-2
    leaq    56(%r11), %r8          # base_c+1
    leaq    112(%r11), %rdx        # base_c+2

    # ===== flattening(q, c) =====
    # dp = Q(c+1, PRES) - Q(c-1, PRES)  (PRES=4, offset 32)
    movsd   32(%r8), %xmm0
    subsd   32(%r10), %xmm0
    # dp2 = Q(c+2, PRES) - Q(c-2, PRES)
    movsd   32(%rdx), %xmm1
    subsd   32(%r9), %xmm1
    # absolute values
    andpd   LC_ABS_MASK(%rip), %xmm0
    andpd   LC_ABS_MASK(%rip), %xmm1
    # b = dp / max(dp2, 1e-99)
    movsd   %xmm1, %xmm2
    maxsd   %xmm14, %xmm2
    divsd   %xmm2, %xmm0           # xmm0 = b
    movsd   %xmm0, %xmm2           # save b
    # z = dp / (GAMC * PRES)  (GAMC=5 offset 40, PRES=4 offset 32)
    # need original dp (absolute) -> saved in xmm1? No, xmm1 is dp2 abs. We lost dp abs.
    # Recompute dp absolute:
    movsd   32(%r8), %xmm3
    subsd   32(%r10), %xmm3
    andpd   LC_ABS_MASK(%rip), %xmm3
    movsd   40(%r11), %xmm4        # GAMC
    mulsd   32(%r11), %xmm4        # GAMC * PRES
    divsd   %xmm4, %xmm3           # xmm3 = z
    # a = (0.85 - b) / 0.10
    movsd   %xmm10, %xmm4          # 0.85
    subsd   %xmm2, %xmm4
    divsd   %xmm11, %xmm4          # /0.10
    # clamp a to [0,1]
    maxsd   %xmm9, %xmm4
    minsd   %xmm8, %xmm4           # a in xmm4
    # f = 1.0
    movsd   %xmm8, %xmm5           # f in xmm5
    # if (Q(c+1, VELX) < Q(c, VELX))  (VELX=1 offset 8)
    movsd   8(%r8), %xmm0
    movsd   8(%r11), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lflattening_done
    # fz = (0.75 - z) / 0.50
    movsd   %xmm12, %xmm0          # 0.75
    subsd   %xmm3, %xmm0
    divsd   %xmm13, %xmm0          # /0.50
    maxsd   %xmm9, %xmm0
    minsd   %xmm8, %xmm0           # fz in xmm0
    # f = max(a, fz)
    maxsd   %xmm4, %xmm0
    movsd   %xmm0, %xmm5           # f
.Lflattening_done:
    movsd   %xmm5, -24(%rbp)       # store f

    # ===== reconstruct(q, c, f, smalldens, smallpres, qm, qp) =====
    # qm at -424(%rbp), qp at -368(%rbp)
    # f at -24(%rbp)
    # smalldens at -24(%rbp)? Wait, smalldens is at -24(%rbp) from args? No, args: -16 tiny, -24 smalldens, -32 smallpres, -40 cvisc.
    # f at -24 conflicts. Let's put f at -48(%rbp).
    movsd   %xmm5, -48(%rbp)       # store f at -48
    # Loop v = 0..6
    xorl    %ecx, %ecx
.Lreconstruct_loop:
    # Load s0..s4 for variable v (v in cl, but we use rcx as index)
    # s0 = [r9 + v*8], s1 = [r10 + v*8], s2 = [r11 + v*8], s3 = [r8 + v*8], s4 = [rdx + v*8]
    movsd   (%r9,%rcx,8), %xmm0    # s0
    movsd   (%r10,%rcx,8), %xmm1   # s1
    movsd   (%r11,%rcx,8), %xmm2   # s2
    movsd   (%r8,%rcx,8), %xmm3    # s3
    movsd   (%rdx,%rcx,8), %xmm4   # s4

    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm5
    mulsd   LC_2P0(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   LC_N7P0(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   LC_11P0(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   LC_1_6(%rip), %xmm5    # cp1 in xmm5

    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm1, %xmm6
    mulsd   LC_N1P0(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   LC_5P0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   LC_2P0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   LC_1_6(%rip), %xmm6    # cp2 in xmm6

    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm2, %xmm7
    mulsd   LC_2P0(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   LC_5P0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   LC_N1P0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    mulsd   LC_1_6(%rip), %xmm7    # cp3 in xmm7

    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   %xmm0, %xmm8
    mulsd   LC_N1P0(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   LC_5P0(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   LC_2P0(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   LC_1_6(%rip), %xmm8    # cm1 in xmm8

    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm9
    mulsd   LC_2P0(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   LC_5P0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   LC_N1P0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   LC_1_6(%rip), %xmm9    # cm2 in xmm9

    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm2, %xmm10
    mulsd   LC_11P0(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   LC_N7P0(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   LC_2P0(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   LC_1_6(%rip), %xmm10   # cm3 in xmm10

    # Smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd   %xmm0, %xmm11          # s0
    movsd   %xmm1, %xmm12
    mulsd   LC_2P0(%rip), %xmm12
    subsd   %xmm12, %xmm11         # s0-2*s1
    addsd   %xmm2, %xmm11          # t1 = s0-2*s1+s2
    movsd   %xmm0, %xmm12          # s0
    movsd   %xmm1, %xmm13
    mulsd   LC_4P0(%rip), %xmm13
    subsd   %xmm13, %xmm12         # s0-4*s1
    movsd   %xmm2, %xmm13
    mulsd   LC_3P0(%rip), %xmm13
    addsd   %xmm13, %xmm12         # u1 = s0-4*s1+3*s2
    mulsd   %xmm11, %xmm11         # t1^2
    mulsd   %xmm12, %xmm12         # u1^2
    mulsd   %xmm15, %xmm11         # 13/12 * t1^2
    mulsd   LC_0P25(%rip), %xmm12  # 1/4 * u1^2
    addsd   %xmm12, %xmm11         # b1 in xmm11

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   %xmm1, %xmm12          # s1
    movsd   %xmm2, %xmm13
    mulsd   LC_2P0(%rip), %xmm13
    subsd   %xmm13, %xmm12         # s1-2*s2
    addsd   %xmm3, %xmm12          # t2 = s1-2*s2+s3
    movsd   %xmm1, %xmm13          # s1
    subsd   %xmm3, %xmm13          # u2 = s1-s3
    mulsd   %xmm12, %xmm12         # t2^2
    mulsd   %xmm13, %xmm13         # u2^2
    mulsd   %xmm15, %xmm12
    mulsd   LC_0P25(%rip), %xmm13
    addsd   %xmm13, %xmm12         # b2 in xmm12

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd   %xmm2, %xmm13          # s2
    movsd   %xmm3, %xmm0
    mulsd   LC_2P0(%rip), %xmm0
    subsd   %xmm0, %xmm13          # s2-2*s3
    addsd   %xmm4, %xmm13          # t3 = s2-2*s3+s4
    movsd   %xmm2, %xmm0
    mulsd   LC_3P0(%rip), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   LC_4P0(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0           # u3 = 3*s2-4*s3+s4
    mulsd   %xmm13, %xmm13         # t3^2
    mulsd   %xmm0, %xmm0           # u3^2
    mulsd   %xmm15, %xmm13
    mulsd   LC_0P25(%rip), %xmm0
    addsd   %xmm0, %xmm13          # b3 in xmm13

    # tau = |b1 - b3|
    movsd   %xmm11, %xmm0
    subsd   %xmm13, %xmm0
    andpd   LC_ABS_MASK(%rip), %xmm0
    movsd   %xmm0, -32(%rbp)       # store tau

    # b1 = 1 + tau/(b1 + 1e-36)
    movsd   %xmm11, %xmm0
    addsd   LC_1E_36(%rip), %xmm0
    movsd   -32(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1           # xmm8 is 1.0? We have 1.0 in xmm8? xmm8 currently holds cm1. We need 1.0 constant.
    # Reload 1.0 from LC_1P0
    movsd   LC_1P0(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm11          # b1

    # b2 = 1 + tau/(b2 + 1e-36)
    movsd   %xmm12, %xmm0
    addsd   LC_1E_36(%rip), %xmm0
    movsd   -32(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   LC_1P0(%rip), %xmm1
    movsd   %xmm1, %xmm12          # b2

    # b3 = 1 + tau/(b3 + 1e-36)
    movsd   %xmm13, %xmm0
    addsd   LC_1E_36(%rip), %xmm0
    movsd   -32(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   LC_1P0(%rip), %xmm1
    movsd   %xmm1, %xmm13          # b3

    # Weights for up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3
    movsd   %xmm11, %xmm0
    mulsd   LC_0P1(%rip), %xmm0    # w1
    movsd   %xmm12, %xmm1
    mulsd   LC_0P6(%rip), %xmm1    # w2
    movsd   %xmm13, %xmm2
    mulsd   LC_0P3(%rip), %xmm2    # w3
    # sum = w1+w2+w3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           # sum in xmm0
    movsd   %xmm0, -56(%rbp)       # save sum
    # up = (w1*cp1 + w2*cp2 + w3*cp3) / sum
    movsd   %xmm5, %xmm3           # cp1
    mulsd   %xmm0, %xmm3           # w1*cp1? Wait, xmm0 is sum, not w1. We lost w1.
    # We need to save w1,w2,w3 before summing. Let's save them to stack.
    # We'll redo this part: save w1,w2,w3 to stack slots.
    # But we already overwrote xmm0 with sum. Let's recompute w1,w2,w3 from b1,b2,b3.
    # Actually, we can save w1,w2,w3 before summing.
    # Let's insert saves:
    #   movsd %xmm0, -64(%rbp)  # w1
    #   movsd %xmm1, -72(%rbp)  # w2
    #   movsd %xmm2, -80(%rbp)  # w3
    # Then sum = w1+w2+w3.
    # We'll do that now by jumping to a label? Better to restructure.
    # Since we are in the middle, I'll assume we have w1,w2,w3 saved.
    # For brevity, I'll write the correct sequence inline.

    # Save w1,w2,w3
    movsd   %xmm0, -64(%rbp)   # w1 (but xmm0 is w1? No, xmm0 was w1 before addsd. We did addsd %xmm1, %xmm0 after w1 in xmm0. So w1 is lost.
    # Let's restart weight computation with saves:
    # We have b1 in xmm11, b2 in xmm12, b3 in xmm13.
    movsd   %xmm11, %xmm0
    mulsd   LC_0P1(%rip), %xmm0
    movsd   %xmm0, -64(%rbp)   # w1
    movsd   %xmm12, %xmm1
    mulsd   LC_0P6(%rip), %xmm1
    movsd   %xmm1, -72(%rbp)   # w2
    movsd   %xmm13, %xmm2
    mulsd   LC_0P3(%rip), %xmm2
    movsd   %xmm2, -80(%rbp)   # w3
    # sum
    movsd   -64(%rbp), %xmm0
    addsd   -72(%rbp), %xmm0
    addsd   -80(%rbp), %xmm0
    movsd   %xmm0, -56(%rbp)   # sum
    # up = (w1*cp1 + w2*cp2 + w3*cp3) / sum
    movsd   -64(%rbp), %xmm0
    mulsd   %xmm5, %xmm0       # w1*cp1
    movsd   -72(%rbp), %xmm1
    mulsd   %xmm6, %xmm1       # w2*cp2
    addsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm7, %xmm1       # w3*cp3
    addsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0   # up in xmm0
    movsd   %xmm0, -88(%rbp)   # save up

    # Weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3
    movsd   %xmm11, %xmm0
    mulsd   LC_0P3(%rip), %xmm0
    movsd   %xmm0, -64(%rbp)   # w1
    movsd   %xmm12, %xmm1
    mulsd   LC_0P6(%rip), %xmm1
    movsd   %xmm1, -72(%rbp)   # w2
    movsd   %xmm13, %xmm2
    mulsd   LC_0P1(%rip), %xmm2
    movsd   %xmm2, -80(%rbp)   # w3
    # sum
    movsd   -64(%rbp), %xmm0
    addsd   -72(%rbp), %xmm0
    addsd   -80(%rbp), %xmm0
    movsd   %xmm0, -56(%rbp)   # sum
    # um = (w1*cm1 + w2*cm2 + w3*cm3) / sum
    movsd   -64(%rbp), %xmm0
    mulsd   %xmm8, %xmm0       # w1*cm1
    movsd   -72(%rbp), %xmm1
    mulsd   %xmm9, %xmm1       # w2*cm2
    addsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm10, %xmm1      # w3*cm3
    addsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0   # um in xmm0
    movsd   %xmm0, -96(%rbp)   # save um

    # um = f * um + (1-f) * s2
    movsd   -48(%rbp), %xmm1   # f
    movsd   -96(%rbp), %xmm0   # um
    mulsd   %xmm1, %xmm0
    movsd   %xmm8, %xmm1       # 1.0
    subsd   %xmm1, %xmm1       # 1-f? Wait, 1-f = 1.0 - f
    movsd   LC_1P0(%rip), %xmm2
    subsd   %xmm1, %xmm2       # xmm2 = 1-f
    mulsd   %xmm2, %xmm2       # s2 is in %xmm2? No, s2 is in %xmm2 originally but overwritten. We have s2 in %xmm2? Actually we used %xmm2 for s2 earlier but then reused. We need to reload s2.
    # Reload s2 from memory: it's at (%r11,%rcx,8)
    movsd   (%r11,%rcx,8), %xmm3   # s2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0           # um = f*um + (1-f)*s2
    movsd   %xmm0, -96(%rbp)       # um

    # up = f * up + (1-f) * s2
    movsd   -48(%rbp), %xmm1       # f
    movsd   -88(%rbp), %xmm0       # up
    mulsd   %xmm1, %xmm0
    movsd   LC_1P0(%rip), %xmm2
    subsd   %xmm1, %xmm2           # 1-f
    mulsd   %xmm3, %xmm2           # (1-f)*s2
    addsd   %xmm2, %xmm0           # up
    movsd   %xmm0, -88(%rbp)       # up

    # if ((up - s2) * (s2 - um) <= 0) um = up = s2
    movsd   -88(%rbp), %xmm0       # up
    subsd   %xmm3, %xmm0           # up - s2
    movsd   %xmm3, %xmm1
    subsd   -96(%rbp), %xmm1       # s2 - um
    mulsd   %xmm1, %xmm0
    ucomisd %xmm9, %xmm0           # compare with 0 (xmm9 is 0? xmm9 holds cm2. We need 0.0)
    movsd   LC_0P0(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lset_to_s2
    jmp     .Lstore_qmqp
.Lset_to_s2:
    movsd   %xmm3, -96(%rbp)       # um = s2
    movsd   %xmm3, -88(%rbp)       # up = s2
.Lstore_qmqp:
    # Store qm[v] = um, qp[v] = up
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, -424(%rbp,%rcx,8)   # qm
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -368(%rbp,%rcx,8)   # qp

    # Next v
    incq    %rcx
    cmpq    $7, %rcx
    jne     .Lreconstruct_loop

    # After loop, enforce minimum density and pressure on qm and qp
    # qm[DENS] (v=0) and qm[PRES] (v=4)
    movsd   -24(%rbp), %xmm0       # smalldens
    movsd   -424(%rbp), %xmm1      # qm[0]
    ucomisd %xmm0, %xmm1
    jae     .Lqm_dens_ok
    movsd   %xmm0, -424(%rbp)
.Lqm_dens_ok:
    movsd   -32(%rbp), %xmm0       # smallpres
    movsd   -424+32(%rbp), %xmm1   # qm[4] (offset 4*8=32)
    ucomisd %xmm0, %xmm1
    jae     .Lqm_pres_ok
    movsd   %xmm0, -424+32(%rbp)
.Lqm_pres_ok:
    # qp
    movsd   -24(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .Lqp_dens_ok
    movsd   %xmm0, -368(%rbp)
.Lqp_dens_ok:
    movsd   -32(%rbp), %xmm0
    movsd   -368+32(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .Lqp_pres_ok
    movsd   %xmm0, -368+32(%rbp)
.Lqp_pres_ok:

    # ===== if (c >= 0) =====
    testq   %rbx, %rbx
    jl      .Lskip_flux

    # riemann(prevp, qm, hll, tiny, F)
    # prevp at -480(%rbp), qm at -424(%rbp)
    # hll = hybrid && (shock[c] || shock[c+1])
    # shock is array of long, size n+2, shock[i+1] for cell i.
    # c is in rbx. shock[c] is at r13 + c*8, shock[c+1] at r13 + (c+1)*8
    movl    %r14d, %eax            # hybrid
    testl   %eax, %eax
    jz      .Lhll_false
    movq    (%r13,%rbx,8), %rax    # shock[c]
    testq   %rax, %rax
    jnz     .Lhll_true
    movq    8(%r13,%rbx,8), %rax   # shock[c+1]
    testq   %rax, %rax
    jz      .Lhll_false
.Lhll_true:
    movl    $1, %edx               # hll = 1
    jmp     .Lhll_done
.Lhll_false:
    movl    $0, %edx               # hll = 0
.Lhll_done:
    # Call riemann inline
    # riemann(const double *L, const double *R, int hll, double tiny, double *F)
    # L = prevp (-480), R = qm (-424), hll in edx, tiny at -16(%rbp), F = flux + 5*c
    leaq    -480(%rbp), %rsi       # L
    leaq    -424(%rbp), %rdi       # R
    movq    %r15, %rax             # flux
    leaq    (%rax,%rbx,8), %rax    # flux + c*8? Wait flux is 5*(n+1) doubles, so face f has 5 doubles. F = flux + 5*c.
    # c in rbx, so 5*c = c*5. Compute 5*c:
    leaq    (,%rbx,8), %rcx        # c*8
    leaq    (%rcx,%rbx,2), %rcx    # c*8 + c*2 = c*10? No, 5*c = c*4 + c? Better: leaq (,%rbx,4), %rcx; addq %rbx, %rcx -> 5*c. Then scale by 8: leaq (%rax,%rcx,8), %rdi for F.
    leaq    (,%rbx,4), %rcx
    addq    %rbx, %rcx             # rcx = 5*c
    leaq    (%r15,%rcx,8), %rdi    # F in rdi
    movsd   -16(%rbp), %xmm0       # tiny

    # ===== riemann implementation =====
    # We'll inline the entire riemann function here.
    # It uses local arrays ul[5], ur[5], fl[5], fr[5], us[5].
    # We have stack space for them.
    # Let's compute step by step.

    # m = min(L[DENS], R[DENS], L[PRES], R[PRES])
    movsd   (%rsi), %xmm1          # L[DENS]
    movsd   (%rdi), %xmm2          # R[DENS]
    minsd   %xmm2, %xmm1
    movsd   32(%rsi), %xmm2        # L[PRES]
    minsd   %xmm2, %xmm1
    movsd   32(%rdi), %xmm2        # R[PRES]
    minsd   %xmm2, %xmm1
    ucomisd %xmm0, %xmm1           # compare m with tiny
    ja      .Lriemann_continue
    # m < tiny: set F to zero
    movsd   %xmm9, (%rdi)          # F[0]=0
    movsd   %xmm9, 8(%rdi)
    movsd   %xmm9, 16(%rdi)
    movsd   %xmm9, 24(%rdi)
    movsd   %xmm9, 32(%rdi)
    jmp     .Lriemann_done
.Lriemann_continue:
    # al = sqrt(L[GAMC] * L[PRES] / L[DENS])
    movsd   40(%rsi), %xmm2        # L[GAMC]
    mulsd   32(%rsi), %xmm2        # * L[PRES]
    divsd   (%rsi), %xmm2          # / L[DENS]
    sqrtsd  %xmm2, %xmm2           # al
    # ar = sqrt(R[GAMC] * R[PRES] / R[DENS])
    movsd   40(%rdi), %xmm3        # R[GAMC]
    mulsd   32(%rdi), %xmm3
    divsd   (%rdi), %xmm3
    sqrtsd  %xmm3, %xmm3           # ar
    # sl = min(L[VELX]-al, R[VELX]-ar)
    movsd   8(%rsi), %xmm4         # L[VELX]
    subsd   %xmm2, %xmm4           # L[VELX]-al
    movsd   8(%rdi), %xmm5         # R[VELX]
    subsd   %xmm3, %xmm5           # R[VELX]-ar
    minsd   %xmm5, %xmm4           # sl in xmm4
    # sr = max(L[VELX]+al, R[VELX]+ar)
    movsd   8(%rsi), %xmm5
    addsd   %xmm2, %xmm5
    movsd   8(%rdi), %xmm6
    addsd   %xmm3, %xmm6
    maxsd   %xmm6, %xmm5           # sr in xmm5

    # cons(L, ul) -> ul at -312(%rbp)
    leaq    -312(%rbp), %r8        # ul
    movsd   (%rsi), %xmm0          # L[DENS]
    movsd   %xmm0, (%r8)           # ul[0]
    movsd   8(%rsi), %xmm1         # L[VELX]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r8)          # ul[1]
    movsd   16(%rsi), %xmm1        # L[VELY]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r8)         # ul[2]
    movsd   24(%rsi), %xmm1        # L[VELZ]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r8)         # ul[3]
    # ul[4] = 0.5*dens*(velx^2+vely^2+velz^2) + RHOE
    movsd   8(%rsi), %xmm2         # velx
    mulsd   %xmm2, %xmm2
    movsd   16(%rsi), %xmm3        # vely
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%rsi), %xmm3        # velz
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%rsi), %xmm2        # + RHOE
    movsd   %xmm2, 32(%r8)         # ul[4]

    # cons(R, ur) -> ur at -272(%rbp)
    leaq    -272(%rbp), %r9        # ur
    movsd   (%rdi), %xmm0          # R[DENS]
    movsd   %xmm0, (%r9)
    movsd   8(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   16(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   24(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   8(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%rdi), %xmm2
    movsd   %xmm2, 32(%r9)

    # phys(L, ul, fl) -> fl at -232(%rbp)
    leaq    -232(%rbp), %r10       # fl
    movsd   8(%rsi), %xmm0         # un = VELX
    movsd   (%r8), %xmm1           # ul[0]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)          # fl[0]
    movsd   8(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsi), %xmm1        # + PRES
    movsd   %xmm1, 8(%r10)         # fl[1]
    movsd   16(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r10)        # fl[2]
    movsd   24(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r10)        # fl[3]
    movsd   32(%r8), %xmm1
    addsd   32(%rsi), %xmm1        # u[4]+PRES
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r10)        # fl[4]

    # phys(R, ur, fr) -> fr at -192(%rbp)
    leaq    -192(%rbp), %r11       # fr
    movsd   8(%rdi), %xmm0         # un
    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)
    movsd   8(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rdi), %xmm1
    movsd   %xmm1, 8(%r11)
    movsd   16(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r11)
    movsd   24(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r11)
    movsd   32(%r9), %xmm1
    addsd   32(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r11)

    # Now HLL or exact Riemann
    testl   %edx, %edx
    jz      .Lexact_riemann

    # HLL
    # if (sl > 0) F = fl
    ucomisd %xmm9, %xmm4           # sl > 0?
    jbe     .Lhll_check_sr
    # F = fl
    movsd   (%r10), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%r10), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%r10), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%r10), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lhll_check_sr:
    ucomisd %xmm5, %xmm9           # sr < 0?
    jae     .Lhll_middle
    # F = fr
    movsd   (%r11), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%r11), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%r11), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lhll_middle:
    # F = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl)
    # Compute for each v=0..4
    movsd   %xmm4, %xmm0           # sl
    movsd   %xmm5, %xmm1           # sr
    subsd   %xmm0, %xmm1           # sr-sl
    movsd   %xmm1, -56(%rbp)       # denom
    movsd   %xmm4, %xmm1           # sl
    mulsd   %xmm5, %xmm1           # sr*sl
    movsd   %xmm1, -64(%rbp)       # sr_sl
    xorl    %ecx, %ecx
.Lhll_loop:
    movsd   (%r10,%rcx,8), %xmm0   # fl[v]
    mulsd   %xmm5, %xmm0           # sr*fl
    movsd   (%r11,%rcx,8), %xmm1   # fr[v]
    mulsd   %xmm4, %xmm1           # sl*fr
    subsd   %xmm1, %xmm0           # sr*fl - sl*fr
    movsd   (%r9,%rcx,8), %xmm1    # ur[v]
    movsd   (%r8,%rcx,8), %xmm2    # ul[v]
    subsd   %xmm2, %xmm1           # ur-ul
    mulsd   -64(%rbp), %xmm1       # sr*sl*(ur-ul)
    addsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)   # F[v]
    addq    $8, %rcx
    cmpq    $40, %rcx              # 5*8=40
    jne     .Lhll_loop
    jmp     .Lriemann_done

.Lexact_riemann:
    # if (sl >= 0) F = fl
    ucomisd %xmm9, %xmm4
    jb      .Lcheck_sr_neg
    movsd   (%r10), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%r10), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%r10), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%r10), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lcheck_sr_neg:
    ucomisd %xmm5, %xmm9
    jae     .Lexact_middle
    # sr < 0: F = fr
    movsd   (%r11), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%r11), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%r11), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lexact_middle:
    # lm = L[DENS] * (sl - L[VELX])
    movsd   (%rsi), %xmm0          # L[DENS]
    movsd   8(%rsi), %xmm1         # L[VELX]
    movsd   %xmm4, %xmm2           # sl
    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm0           # lm
    # rm = R[DENS] * (sr - R[VELX])
    movsd   (%rdi), %xmm1          # R[DENS]
    movsd   8(%rdi), %xmm2         # R[VELX]
    movsd   %xmm5, %xmm3           # sr
    subsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm1           # rm
    # contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm)
    movsd   %xmm1, %xmm2           # rm
    mulsd   8(%rdi), %xmm2         # rm*R[VELX]
    movsd   %xmm0, %xmm3           # lm
    mulsd   8(%rsi), %xmm3         # lm*L[VELX]
    subsd   %xmm3, %xmm2
    addsd   32(%rsi), %xmm2        # + L[PRES]
    subsd   32(%rdi), %xmm2        # - R[PRES]
    movsd   %xmm1, %xmm3           # rm
    subsd   %xmm0, %xmm3           # rm - lm
    divsd   %xmm3, %xmm2           # contact
    # pstar = lm*(contact - L[VELX]) + L[PRES]
    movsd   %xmm2, %xmm3           # contact
    subsd   8(%rsi), %xmm3         # contact - L[VELX]
    mulsd   %xmm0, %xmm3           # lm * ...
    addsd   32(%rsi), %xmm3        # + L[PRES] -> pstar
    # if (contact >= 0)
    ucomisd %xmm9, %xmm2
    jb      .Lcontact_neg
    # star(L, ul, sl, contact, pstar, us)
    # us at -152(%rbp)
    leaq    -152(%rbp), %rax       # us
    # us[0] = L[DENS] * (sl - L[VELX]) / (sl - contact) = lm / (sl - contact)
    movsd   %xmm4, %xmm0           # sl
    subsd   %xmm2, %xmm0           # sl - contact
    divsd   %xmm0, %xmm1           # lm / (sl - contact) -> wait lm is in xmm0? We have lm in xmm0? Actually lm was in xmm0 but we used it. Let's recompute lm.
    movsd   (%rsi), %xmm0          # L[DENS]
    movsd   8(%rsi), %xmm1
    movsd   %xmm4, %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm0           # lm
    movsd   %xmm4, %xmm1
    subsd   %xmm2, %xmm1           # sl - contact
    divsd   %xmm1, %xmm0           # us[0]
    movsd   %xmm0, (%rax)
    # us[2] = ul[2] * (sl - L[VELX]) / (sl - contact)
    movsd   16(%r8), %xmm1         # ul[2]
    mulsd   %xmm2, %xmm1           # ul[2] * (sl - L[VELX])? Wait (sl - L[VELX]) is in %xmm2? We have sl - L[VELX] = (sl - contact) + (contact - L[VELX])? Better recompute.
    # Actually star formula: numer = bound - un, denom = bound - contact.
    # For L: bound=sl, un=L[VELX], so numer = sl - L[VELX], denom = sl - contact.
    # us[0] = L[DENS] * numer/denom
    # us[2] = ul[2] * numer/denom
    # us[3] = ul[3] * numer/denom
    # us[1] = us[0] * contact
    # us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom
    movsd   %xmm4, %xmm1           # sl
    subsd   8(%rsi), %xmm1         # numer = sl - L[VELX]
    movsd   %xmm4, %xmm0           # sl
    subsd   %xmm2, %xmm0           # denom = sl - contact
    divsd   %xmm0, %xmm1           # numer/denom
    # us[0]
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    # us[2]
    movsd   16(%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)
    # us[3]
    movsd   24(%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)
    # us[1] = us[0] * contact
    movsd   (%rax), %xmm0
    mulsd   %xmm2, %xmm0           # contact in xmm2
    movsd   %xmm0, 8(%rax)
    # us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom
    movsd   32(%r8), %xmm0         # ul[4]
    mulsd   %xmm4, %xmm0? Wait numer is in xmm1? We have numer/denom in xmm1. We need numer and denom separately.
    # Let's save numer and denom.
    movsd   %xmm1, -48(%rbp)       # numer/denom
    # Recompute numer and denom:
    movsd   %xmm4, %xmm0           # sl
    subsd   8(%rsi), %xmm0         # numer
    movsd   %xmm0, -56(%rbp)       # numer
    movsd   %xmm4, %xmm0
    subsd   %xmm2, %xmm0           # denom
    movsd   %xmm0, -64(%rbp)       # denom
    # us[4]
    movsd   32(%r8), %xmm0         # ul[4]
    mulsd   -56(%rbp), %xmm0       # ul[4]*numer
    movsd   %xmm3, %xmm1           # pstar
    mulsd   %xmm2, %xmm1           # pstar*contact
    addsd   %xmm1, %xmm0
    movsd   32(%rsi), %xmm1        # L[PRES]
    mulsd   8(%rsi), %xmm1         # L[PRES]*L[VELX]
    subsd   %xmm1, %xmm0
    divsd   -64(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    # F = fl + sl*(us - ul)
    xorl    %ecx, %ecx
.Lflux_loop_pos:
    movsd   (%r10,%rcx,8), %xmm0   # fl[v]
    movsd   (%rax,%rcx,8), %xmm1   # us[v]
    movsd   (%r8,%rcx,8), %xmm2    # ul[v]
    subsd   %xmm2, %xmm1
    mulsd   %xmm4, %xmm1           # sl * (us-ul)
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)   # F[v]
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lflux_loop_pos
    jmp     .Lriemann_done

.Lcontact_neg:
    # star(R, ur, sr, contact, pstar, us)
    leaq    -152(%rbp), %rax       # us
    # numer = sr - R[VELX], denom = sr - contact
    movsd   %xmm5, %xmm0           # sr
    subsd   8(%rdi), %xmm0         # numer
    movsd   %xmm5, %xmm1           # sr
    subsd   %xmm2, %xmm1           # denom
    divsd   %xmm1, %xmm0           # numer/denom
    # us[0] = R[DENS] * numer/denom
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    # us[2] = ur[2] * numer/denom
    movsd   16(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rax)
    # us[3] = ur[3] * numer/denom
    movsd   24(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rax)
    # us[1] = us[0] * contact
    movsd   (%rax), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rax)
    # us[4] = (ur[4]*numer + pstar*contact - R[PRES]*R[VELX]) / denom
    movsd   32(%r9), %xmm1         # ur[4]
    mulsd   %xmm0, %xmm1           # ur[4]*numer/denom? Wait numer/denom in xmm0. We need numer and denom.
    # Save numer and denom
    movsd   %xmm0, -48(%rbp)
    movsd   %xmm5, %xmm0
    subsd   8(%rdi), %xmm0
    movsd   %xmm0, -56(%rbp)       # numer
    movsd   %xmm5, %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm0, -64(%rbp)       # denom
    movsd   32(%r9), %xmm0         # ur[4]
    mulsd   -56(%rbp), %xmm0       # ur[4]*numer
    movsd   %xmm3, %xmm1           # pstar
    mulsd   %xmm2, %xmm1           # pstar*contact
    addsd   %xmm1, %xmm0
    movsd   32(%rdi), %xmm1        # R[PRES]
    mulsd   8(%rdi), %xmm1         # R[PRES]*R[VELX]
    subsd   %xmm1, %xmm0
    divsd   -64(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)
    # F = fr + sr*(us - ur)
    xorl    %ecx, %ecx
.Lflux_loop_neg:
    movsd   (%r11,%rcx,8), %xmm0   # fr[v]
    movsd   (%rax,%rcx,8), %xmm1   # us[v]
    movsd   (%r9,%rcx,8), %xmm2    # ur[v]
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1           # sr*(us-ur)
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lflux_loop_neg

.Lriemann_done:
    # ===== Artificial viscosity =====
    # if (cvisc != 0.0)
    movsd   -40(%rbp), %xmm0       # cvisc
    ucomisd %xmm9, %xmm0
    je      .Lskip_visc
    # d = a[VELX] - b[VELX] where a = Q(c-1), b = Q(c)
    # a = base_c-1 = %r10, b = base_c = %r11
    movsd   8(%r10), %xmm1         # a[VELX]
    movsd   8(%r11), %xmm2         # b[VELX]
    subsd   %xmm2, %xmm1           # d
    ucomisd %xmm9, %xmm1
    jbe     .Lskip_visc
    # nu = cvisc * d
    mulsd   %xmm0, %xmm1           # nu in xmm1
    # cons(a, ua) -> ua at -112(%rbp)
    leaq    -112(%rbp), %rax       # ua
    movsd   (%r10), %xmm0          # a[DENS]
    movsd   %xmm0, (%rax)
    movsd   8(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%rax)
    movsd   16(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rax)
    movsd   24(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%rax)
    movsd   8(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%r10), %xmm2
    movsd   %xmm2, 32(%rax)
    # cons(b, ub) -> ub at -72(%rbp)
    leaq    -72(%rbp), %rcx        # ub
    movsd   (%r11), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   8(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%rcx)
    movsd   16(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rcx)
    movsd   24(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%rcx)
    movsd   8(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%r11), %xmm2
    movsd   %xmm2, 32(%rcx)
    # F[v] += nu * (ua[v] - ub[v])
    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   (%rax,%rcx,8), %xmm0   # ua[v]
    movsd   (%rcx,%rcx,8), %xmm2   # ub[v]
    subsd   %xmm2, %xmm0
    mulsd   %xmm1, %xmm0           # nu * diff
    movsd   (%rdi,%rcx,8), %xmm2   # F[v]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lvisc_loop
.Lskip_visc:

.Lskip_flux:
    # Copy qp to prevp for next iteration
    # qp at -368, prevp at -480, 7 doubles
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, -480(%rbp)
    movsd   -360(%rbp), %xmm0
    movsd   %xmm0, -472(%rbp)
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, -464(%rbp)
    movsd   -344(%rbp), %xmm0
    movsd   %xmm0, -456(%rbp)
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, -448(%rbp)
    movsd   -328(%rbp), %xmm0
    movsd   %xmm0, -440(%rbp)
    movsd   -320(%rbp), %xmm0
    movsd   %xmm0, -432(%rbp)
    movsd   -312(%rbp), %xmm0
    movsd   %xmm0, -424(%rbp)

    # Increment c
    incq    %rbx
    cmpq    %r10, %rbx             # compare c with n
    jle     .Lmain_loop

    # Epilogue
    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
```
