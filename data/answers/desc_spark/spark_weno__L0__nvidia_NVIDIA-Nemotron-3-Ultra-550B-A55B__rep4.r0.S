.section .rodata
.align 16
const_1e_36:      .double 1e-36
const_13_12:      .double 1.0833333333333333
const_0_25:       .double 0.25
const_1:          .double 1.0
const_2:          .double 2.0
const_4:          .double 4.0
const_3:          .double 3.0
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_2_6:        .double 0.3333333333333333
const_m7_6:       .double -1.1666666666666667
const_11_6:       .double 1.8333333333333333
const_m1_6:       .double -0.16666666666666666
const_5_6:        .double 0.8333333333333333
abs_mask:         .quad   0x7fffffffffffffff

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    #   xmm0 = smalldens
    #   xmm1 = smallpres
    #   rcx = qm
    #   r8  = qp

    # Save n in r9, initialize i=0 in rdi, base_i = q in r11
    mov     %rdi, %r9           # r9 = n
    xor     %rdi, %rdi          # rdi = i = 0
    mov     %rsi, %r11          # r11 = base_i = q

    # Move smalldens, smallpres to xmm2, xmm3
    movsd   %xmm0, %xmm2        # xmm2 = smalldens
    movsd   %xmm1, %xmm3        # xmm3 = smallpres

    # Load constant values into xmm4..xmm7
    movsd   const_1e_36(%rip), %xmm4
    movsd   const_13_12(%rip), %xmm5
    movsd   const_0_25(%rip), %xmm6
    movsd   const_1(%rip), %xmm7

    # Outer loop over i
.Louter:
    # Load f = flat[i]
    movsd   (%rdx,%rdi,8), %xmm0
    # 1-f
    movsd   %xmm7, %xmm1
    subsd   %xmm0, %xmm1        # xmm1 = 1-f

    # Inner loop over v (0..6)
    xor     %r10, %r10          # r10 = v = 0

.Linner:
    # Load s0..s4 from q
    # s0 = q[base_i + 8*v]
    # s1 = q[base_i + 56 + 8*v]
    # s2 = q[base_i + 112 + 8*v]
    # s3 = q[base_i + 168 + 8*v]
    # s4 = q[base_i + 224 + 8*v]
    movsd   (%r11,%r10,8), %xmm8
    movsd   56(%r11,%r10,8), %xmm9
    movsd   112(%r11,%r10,8), %xmm10
    movsd   168(%r11,%r10,8), %xmm11
    movsd   224(%r11,%r10,8), %xmm12

    # Store s0..s4 to stack (red zone)
    movsd   %xmm8, -40(%rsp)
    movsd   %xmm9, -32(%rsp)
    movsd   %xmm10, -24(%rsp)
    movsd   %xmm11, -16(%rsp)
    movsd   %xmm12, -8(%rsp)

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm9, %xmm13
    mulsd   const_2(%rip), %xmm13
    movsd   %xmm8, %xmm14
    subsd   %xmm13, %xmm14
    addsd   %xmm10, %xmm14          # xmm14 = t1
    # u1 = s0 - 4*s1 + 3*s2
    movsd   %xmm9, %xmm13
    mulsd   const_4(%rip), %xmm13
    movsd   %xmm8, %xmm15
    subsd   %xmm13, %xmm15
    movsd   %xmm10, %xmm13
    mulsd   const_3(%rip), %xmm13
    addsd   %xmm13, %xmm15          # xmm15 = u1
    # b1
    mulsd   %xmm14, %xmm14          # t1^2
    mulsd   %xmm15, %xmm15          # u1^2
    mulsd   %xmm5, %xmm14           # 13/12 * t1^2
    mulsd   %xmm6, %xmm15           # 0.25 * u1^2
    addsd   %xmm15, %xmm14          # b1 in xmm14
    movsd   %xmm14, %xmm13          # xmm13 = b1

    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    # t2 = s1 - 2*s2 + s3
    movsd   %xmm10, %xmm14
    mulsd   const_2(%rip), %xmm14
    movsd   %xmm9, %xmm15
    subsd   %xmm14, %xmm15
    addsd   %xmm11, %xmm15          # xmm15 = t2
    # u2 = s1 - s3
    movsd   %xmm9, %xmm14
    subsd   %xmm11, %xmm14          # xmm14 = u2
    # b2
    mulsd   %xmm15, %xmm15
    mulsd   %xmm14, %xmm14
    mulsd   %xmm5, %xmm15
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm15          # b2 in xmm15
    movsd   %xmm15, %xmm14          # xmm14 = b2

    # Store b1, b2 to stack (free xmm13, xmm14 for b3 computation)
    movsd   %xmm13, -48(%rsp)
    movsd   %xmm14, -56(%rsp)

    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    # t3 = s2 - 2*s3 + s4
    movsd   %xmm11, %xmm13
    mulsd   const_2(%rip), %xmm13
    movsd   %xmm10, %xmm14
    subsd   %xmm13, %xmm14
    addsd   %xmm12, %xmm14          # xmm14 = t3
    # u3 = 3*s2 - 4*s3 + s4
    movsd   %xmm10, %xmm13
    mulsd   const_3(%rip), %xmm13
    movsd   %xmm11, %xmm15
    mulsd   const_4(%rip), %xmm15
    subsd   %xmm15, %xmm13
    addsd   %xmm12, %xmm13          # xmm13 = u3
    # b3
    mulsd   %xmm14, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   %xmm5, %xmm14
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm14          # b3 in xmm14
    movsd   %xmm14, %xmm15          # xmm15 = b3

    # Reload b1, b2
    movsd   -48(%rsp), %xmm13       # xmm13 = b1
    movsd   -56(%rsp), %xmm14       # xmm14 = b2

    # tau = |b1 - b3|
    movsd   %xmm13, %xmm8
    subsd   %xmm15, %xmm8           # xmm8 = b1 - b3
    andpd   abs_mask(%rip), %xmm8   # absolute value

    # b1 = 1 + tau/(b1+1e-36)
    movsd   %xmm13, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm7, %xmm10
    movsd   %xmm10, %xmm13          # new b1

    # b2 = 1 + tau/(b2+1e-36)
    movsd   %xmm14, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm7, %xmm10
    movsd   %xmm10, %xmm14          # new b2

    # b3 = 1 + tau/(b3+1e-36)
    movsd   %xmm15, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm7, %xmm10
    movsd   %xmm10, %xmm15          # new b3

    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd   const_0_1(%rip), %xmm9
    mulsd   %xmm9, %xmm13           # a1
    movsd   const_0_6(%rip), %xmm9
    mulsd   %xmm9, %xmm14           # a2
    movsd   const_0_3(%rip), %xmm9
    mulsd   %xmm9, %xmm15           # a3

    # Store a1, a2, a3 to stack
    movsd   %xmm13, -48(%rsp)
    movsd   %xmm14, -56(%rsp)
    movsd   %xmm15, -64(%rsp)

    # inv = 1/(a1+a2+a3)
    movsd   %xmm13, %xmm8
    addsd   %xmm14, %xmm8
    addsd   %xmm15, %xmm8
    movsd   %xmm7, %xmm9
    divsd   %xmm8, %xmm9
    movsd   %xmm9, %xmm8            # xmm8 = inv

    # Reload s0..s4 from stack into xmm9..xmm13
    movsd   -40(%rsp), %xmm9        # s0
    movsd   -32(%rsp), %xmm10       # s1
    movsd   -24(%rsp), %xmm11       # s2
    movsd   -16(%rsp), %xmm12       # s3
    movsd   -8(%rsp), %xmm13        # s4

    # Compute up = inv * ( a1*(2/6*s0 -7/6*s1 +11/6*s2)
    #                      + a2*(-1/6*s1 +5/6*s2 +2/6*s3)
    #                      + a3*(2/6*s2 +5/6*s3 -1/6*s4) )
    # term1
    movsd   %xmm9, %xmm14           # s0
    mulsd   const_2_6(%rip), %xmm14
    movsd   %xmm10, %xmm15          # s1
    mulsd   const_m7_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm11, %xmm15          # s2
    mulsd   const_11_6(%rip), %xmm15
    addsd   %xmm15, %xmm14          # comb1 in xmm14
    movsd   -48(%rsp), %xmm15       # a1
    mulsd   %xmm15, %xmm14          # term1 in xmm14
    movsd   %xmm14, %xmm9           # accumulate in xmm9

    # term2
    movsd   %xmm10, %xmm14          # s1
    mulsd   const_m1_6(%rip), %xmm14
    movsd   %xmm11, %xmm15          # s2
    mulsd   const_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm12, %xmm15          # s3
    mulsd   const_2_6(%rip), %xmm15
    addsd   %xmm15, %xmm14          # comb2 in xmm14
    movsd   -56(%rsp), %xmm15       # a2
    mulsd   %xmm15, %xmm14          # term2 in xmm14
    addsd   %xmm14, %xmm9           # xmm9 = term1+term2

    # term3
    movsd   %xmm11, %xmm14          # s2
    mulsd   const_2_6(%rip), %xmm14
    movsd   %xmm12, %xmm15          # s3
    mulsd   const_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm13, %xmm15          # s4
    mulsd   const_m1_6(%rip), %xmm15
    addsd   %xmm15, %xmm14          # comb3 in xmm14
    movsd   -64(%rsp), %xmm15       # a3
    mulsd   %xmm15, %xmm14          # term3 in xmm14
    addsd   %xmm14, %xmm9           # xmm9 = sum

    # up = inv * sum
    mulsd   %xmm8, %xmm9
    # up = f*up + (1-f)*s2
    movsd   %xmm0, %xmm14
    mulsd   %xmm14, %xmm9
    movsd   %xmm1, %xmm14
    movsd   %xmm11, %xmm15          # s2
    mulsd   %xmm14, %xmm15
    addsd   %xmm15, %xmm9           # up in xmm9

    # Compute um = inv * ( a1*(-1/6*s0 +5/6*s1 +2/6*s2)
    #                      + a2*(2/6*s1 +5/6*s2 -1/6*s3)
    #                      + a3*(11/6*s2 -7/6*s3 +2/6*s4) )
    # Reload s0 (was overwritten)
    movsd   -40(%rsp), %xmm14       # s0

    # term1_um
    movsd   %xmm14, %xmm15          # s0
    mulsd   const_m1_6(%rip), %xmm15
    movsd   %xmm10, %xmm9           # s1
    mulsd   const_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm15
    movsd   %xmm11, %xmm9           # s2
    mulsd   const_2_6(%rip), %xmm9
    addsd   %xmm9, %xmm15           # comb1_um in xmm15
    movsd   -48(%rsp), %xmm9        # a1
    mulsd   %xmm9, %xmm15           # term1_um in xmm15

    # term2_um
    movsd   %xmm10, %xmm9           # s1
    mulsd   const_2_6(%rip), %xmm9
    movsd   %xmm11, %xmm14          # s2
    mulsd   const_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    movsd   %xmm12, %xmm14          # s3
    mulsd   const_m1_6(%rip), %xmm14
    addsd   %xmm14, %xmm9           # comb2_um in xmm9
    movsd   -56(%rsp), %xmm14       # a2
    mulsd   %xmm14, %xmm9           # term2_um in xmm9

    # accumulate term1+term2 in xmm15
    addsd   %xmm9, %xmm15           # xmm15 = term1+term2

    # term3_um
    movsd   %xmm11, %xmm9           # s2
    mulsd   const_11_6(%rip), %xmm9
    movsd   %xmm12, %xmm14          # s3
    mulsd   const_m7_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    movsd   %xmm13, %xmm14          # s4
    mulsd   const_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm9           # comb3_um in xmm9
    movsd   -64(%rsp), %xmm14       # a3
    mulsd   %xmm14, %xmm9           # term3_um in xmm9

    # sum
    addsd   %xmm9, %xmm15           # xmm15 = sum

    # um = inv * sum
    mulsd   %xmm8, %xmm15
    # um = f*um + (1-f)*s2
    movsd   %xmm0, %xmm9
    mulsd   %xmm9, %xmm15
    movsd   %xmm1, %xmm9
    movsd   %xmm11, %xmm14          # s2
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm15          # um in xmm15

    # Conditional: if ((up-s2)*(s2-um) <= 0) up=um=s2
    movsd   %xmm9, %xmm14           # up
    subsd   %xmm11, %xmm14          # up - s2
    movsd   %xmm11, %xmm9           # s2
    subsd   %xmm15, %xmm9           # s2 - um
    mulsd   %xmm9, %xmm14           # (up-s2)*(s2-um)
    xorpd   %xmm9, %xmm9            # zero
    ucomisd %xmm9, %xmm14
    jbe     .Lcond_true
    jmp     .Lcond_false

.Lcond_true:
    movsd   %xmm11, %xmm9           # up = s2
    movsd   %xmm11, %xmm15          # um = s2

.Lcond_false:
    # Store up to qp[7*i+v], um to qm[7*i+v]
    # qp address: r8 + (7*rdi + r10)*8 = r8 + 56*rdi + 8*r10
    leaq    (%r8,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax     # %rax = r8 + 16*rdi? Wait, 7*8=56. Better: leaq (%r8,%rdi,56), %rax? But scale max 8. Use two steps:
    leaq    (%r8,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax     # 16*rdi
    leaq    (%rax,%rdi,8), %rax     # 24*rdi
    leaq    (%rax,%rdi,8), %rax     # 32*rdi
    leaq    (%rax,%rdi,8), %rax     # 40*rdi
    leaq    (%rax,%rdi,8), %rax     # 48*rdi
    leaq    (%rax,%rdi,8), %rax     # 56*rdi
    addq    %r10, %rax
    addq    %r10, %rax
    addq    %r10, %rax              # %rax = r8 + 56*rdi + 8*r10
    movsd   %xmm9, (%rax)           # qp[7*i+v] = up

    # qm address: rcx + 56*rdi + 8*r10
    leaq    (%rcx,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    addq    %r10, %rax
    addq    %r10, %rax
    addq    %r10, %rax
    movsd   %xmm15, (%rax)          # qm[7*i+v] = um

    # Next v
    incq    %r10
    cmpq    $7, %r10
    jne     .Linner

    # After inner loop, apply smalldens/smallpres to DENS (v=0) and PRES (v=4) for qp and qm
    # qp base for cell i: r8 + 56*rdi
    leaq    (%r8,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax     # %rax = r8 + 56*rdi

    # DENS (offset 0)
    movsd   (%rax), %xmm9
    ucomisd %xmm2, %xmm9
    ja      .Lskip_qp_dens
    movsd   %xmm2, (%rax)
.Lskip_qp_dens:
    # PRES (offset 32)
    movsd   32(%rax), %xmm9
    ucomisd %xmm3, %xmm9
    ja      .Lskip_qp_pres
    movsd   %xmm3, 32(%rax)
.Lskip_qp_pres:

    # qm base for cell i: rcx + 56*rdi
    leaq    (%rcx,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rax,%rdi,8), %rax

    # DENS
    movsd   (%rax), %xmm9
    ucomisd %xmm2, %xmm9
    ja      .Lskip_qm_dens
    movsd   %xmm2, (%rax)
.Lskip_qm_dens:
    # PRES
    movsd   32(%rax), %xmm9
    ucomisd %xmm3, %xmm9
    ja      .Lskip_qm_pres
    movsd   %xmm3, 32(%rax)
.Lskip_qm_pres:

    # Next i
    addq    $56, %r11               # base_i += 56
    incq    %rdi
    cmpq    %r9, %rdi
    jne     .Louter

    ret
.size spark_weno, .-spark_weno
