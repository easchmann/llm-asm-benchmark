    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    # Arguments:
    #   rdi   = n
    #   rsi   = q
    #   rdx   = flat
    #   xmm0  = smalldens
    #   xmm1  = smallpres
    #   rcx   = qm
    #   r8    = qp
    movsd   %xmm0, %xmm14             # preserve smalldens
    movsd   %xmm1, %xmm15             # preserve smallpres

    testq   %rdi, %rdi
    jle     .Ldone
    movq    %r8, %r11                 # current qp cell

.Lcell_loop:
    movsd   (%rdx), %xmm13            # f = flat[i]
    xorl    %eax, %eax                # byte offset of variable v

.Lvariable_loop:
    # The five stencils are 7 doubles apart.  At the start of cell i,
    # rsi points at Q(i-2,0).
    movsd   0(%rsi,%rax,1), %xmm2     # s0
    movsd   56(%rsi,%rax,1), %xmm3    # s1
    movsd   112(%rsi,%rax,1), %xmm4   # s2
    movsd   168(%rsi,%rax,1), %xmm5   # s3
    movsd   224(%rsi,%rax,1), %xmm6   # s4

    # b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm7
    movsd   %xmm3, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm7
    addsd   %xmm4, %xmm7

    movsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   .Lfour(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   .Lthree(%rip), %xmm12
    addsd   %xmm12, %xmm11

    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm7            # b1

    # b2: t = s1 - 2*s2 + s3, u = s1 - s3
    movsd   %xmm3, %xmm8
    movsd   %xmm4, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm8
    addsd   %xmm5, %xmm8

    movsd   %xmm3, %xmm11
    subsd   %xmm5, %xmm11

    mulsd   %xmm8, %xmm8
    mulsd   .Lc13_12(%rip), %xmm8
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm8            # b2

    # b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4
    movsd   %xmm4, %xmm9
    movsd   %xmm5, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm9
    addsd   %xmm6, %xmm9

    movsd   %xmm4, %xmm11
    mulsd   .Lthree(%rip), %xmm11
    movsd   %xmm5, %xmm12
    mulsd   .Lfour(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm6, %xmm11

    mulsd   %xmm9, %xmm9
    mulsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm9            # b3

    # tau = abs(b1-b3), followed by the three WENO-Z weight factors.
    movsd   %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   .Labs_mask(%rip), %xmm10  # tau

    addsd   .Lepsilon(%rip), %xmm7
    movsd   %xmm10, %xmm11
    divsd   %xmm7, %xmm11
    addsd   .Lone(%rip), %xmm11
    movsd   %xmm11, %xmm7            # adjusted b1

    addsd   .Lepsilon(%rip), %xmm8
    movsd   %xmm10, %xmm11
    divsd   %xmm8, %xmm11
    addsd   .Lone(%rip), %xmm11
    movsd   %xmm11, %xmm8            # adjusted b2

    addsd   .Lepsilon(%rip), %xmm9
    movsd   %xmm10, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .Lone(%rip), %xmm11
    movsd   %xmm11, %xmm9            # adjusted b3

    # Right-face weights: a1=.1*b1, a2=.6*b2, a3=.3*b3.
    movsd   %xmm7, %xmm0
    mulsd   .Lc01(%rip), %xmm0
    movsd   %xmm8, %xmm1
    mulsd   .Lc06(%rip), %xmm1
    movsd   %xmm9, %xmm11
    mulsd   .Lc03(%rip), %xmm11

    movsd   %xmm0, %xmm10
    addsd   %xmm1, %xmm10
    addsd   %xmm11, %xmm10
    movsd   .Lone(%rip), %xmm12
    divsd   %xmm10, %xmm12           # inv

    # Normalize the three weights; XMM0, XMM1 and XMM11 become
    # inv*a1, inv*a2 and inv*a3 respectively.
    mulsd   %xmm12, %xmm0
    mulsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm11

    # First right-face candidate polynomial.
    movsd   %xmm2, %xmm12
    mulsd   .Lc2_6(%rip), %xmm12
    movsd   %xmm3, %xmm10
    mulsd   .Lcm7_6(%rip), %xmm10
    addsd   %xmm10, %xmm12
    movsd   %xmm4, %xmm10
    mulsd   .Lc11_6(%rip), %xmm10
    addsd   %xmm10, %xmm12
    mulsd   %xmm0, %xmm12

    # Second right-face candidate polynomial.  XMM0 is now free.
    movsd   %xmm3, %xmm10
    mulsd   .Lcm1_6(%rip), %xmm10
    movsd   %xmm4, %xmm0
    mulsd   .Lc5_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    movsd   %xmm5, %xmm0
    mulsd   .Lc2_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm12

    # Third right-face candidate polynomial.
    movsd   %xmm4, %xmm10
    mulsd   .Lc2_6(%rip), %xmm10
    movsd   %xmm5, %xmm0
    mulsd   .Lc5_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    movsd   %xmm6, %xmm0
    mulsd   .Lcm1_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm12

    # up = f*up + (1-f)*s2.  Save it while constructing um.
    mulsd   %xmm13, %xmm12
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm13, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm12
    movsd   %xmm12, (%r11,%rax,1)

    # Left-face weights: a1=.3*b1, a2=.6*b2, a3=.1*b3.
    movsd   %xmm7, %xmm0
    mulsd   .Lc03(%rip), %xmm0
    movsd   %xmm8, %xmm1
    mulsd   .Lc06(%rip), %xmm1
    movsd   %xmm9, %xmm11
    mulsd   .Lc01(%rip), %xmm11

    movsd   %xmm0, %xmm10
    addsd   %xmm1, %xmm10
    addsd   %xmm11, %xmm10
    movsd   .Lone(%rip), %xmm12
    divsd   %xmm10, %xmm12           # inv

    mulsd   %xmm12, %xmm0
    mulsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm11

    # First left-face candidate polynomial.
    movsd   %xmm2, %xmm12
    mulsd   .Lcm1_6(%rip), %xmm12
    movsd   %xmm3, %xmm10
    mulsd   .Lc5_6(%rip), %xmm10
    addsd   %xmm10, %xmm12
    movsd   %xmm4, %xmm10
    mulsd   .Lc2_6(%rip), %xmm10
    addsd   %xmm10, %xmm12
    mulsd   %xmm0, %xmm12

    # Second left-face candidate polynomial.
    movsd   %xmm3, %xmm10
    mulsd   .Lc2_6(%rip), %xmm10
    movsd   %xmm4, %xmm0
    mulsd   .Lc5_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    movsd   %xmm5, %xmm0
    mulsd   .Lcm1_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm12

    # Third left-face candidate polynomial.
    movsd   %xmm4, %xmm10
    mulsd   .Lc11_6(%rip), %xmm10
    movsd   %xmm5, %xmm0
    mulsd   .Lcm7_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    movsd   %xmm6, %xmm0
    mulsd   .Lc2_6(%rip), %xmm0
    addsd   %xmm0, %xmm10
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm12

    # um = f*um + (1-f)*s2
    mulsd   %xmm13, %xmm12
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm13, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm12
    movsd   %xmm12, (%rcx,%rax,1)

    # If (up-s2)*(s2-um) <= 0, replace both values by s2.
    # Unordered results take the "keep" path, as in the C comparison.
    movsd   (%r11,%rax,1), %xmm10
    subsd   %xmm4, %xmm10
    movsd   %xmm4, %xmm0
    subsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm10
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jp      .Lkeep_reconstruction
    ja      .Lkeep_reconstruction
    movsd   %xmm4, (%r11,%rax,1)
    movsd   %xmm4, (%rcx,%rax,1)

.Lkeep_reconstruction:
    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lvariable_loop

    # Apply the density and pressure floors.  Comparing in the reverse
    # direction makes JBE skip the store for >= and for unordered values.
    movsd   (%r11), %xmm0
    ucomisd %xmm0, %xmm14
    jbe     .Lqp_density_ok
    movsd   %xmm14, (%r11)
.Lqp_density_ok:

    movsd   32(%r11), %xmm0
    ucomisd %xmm0, %xmm15
    jbe     .Lqp_pressure_ok
    movsd   %xmm15, 32(%r11)
.Lqp_pressure_ok:

    movsd   (%rcx), %xmm0
    ucomisd %xmm0, %xmm14
    jbe     .Lqm_density_ok
    movsd   %xmm14, (%rcx)
.Lqm_density_ok:

    movsd   32(%rcx), %xmm0
    ucomisd %xmm0, %xmm15
    jbe     .Lqm_pressure_ok
    movsd   %xmm15, 32(%rcx)
.Lqm_pressure_ok:

    addq    $56, %rsi                 # next stencil
    addq    $8, %rdx                  # next flat value
    addq    $56, %rcx                 # next qm cell
    addq    $56, %r11                 # next qp cell
    decq    %rdi
    jne     .Lcell_loop

.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0xffffffffffffffff

    .p2align 3
.Lzero_or_padding:
    .double 0.0
.Lone:
    .double 1.0
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lquarter:
    .double 0.25
.Lepsilon:
    .double 1.0e-36
.Lc13_12:
    .double 1.083333333333333333333333333333
.Lc01:
    .double 0.1
.Lc03:
    .double 0.3
.Lc06:
    .double 0.6
.Lc2_6:
    .double 0.333333333333333333333333333333
.Lcm1_6:
    .double -0.166666666666666666666666666667
.Lc5_6:
    .double 0.833333333333333333333333333333
.Lcm7_6:
    .double -1.166666666666666666666666666667
.Lc11_6:
    .double 1.833333333333333333333333333333

    .section .note.GNU-stack,"",@progbits
