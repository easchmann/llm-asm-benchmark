.text
.globl spark_weno
.type spark_weno, @function

# System V register arguments:
#   rdi = n, rsi = q, rdx = flat
#   xmm0 = smalldens, xmm1 = smallpres
#   rcx = qm, r8 = qp
#
# Stack slots:
#    0: s0       8: s1      16: s2      24: s3      32: s4
#   40: b1      48: b2      56: b3      64: f
#   72: smalldens           80: smallpres
#   88: right candidate     96: left candidate

spark_weno:
    subq    $112, %rsp
    movsd   %xmm0, 72(%rsp)
    movsd   %xmm1, 80(%rsp)
    movq    %rcx, %r9              # current qm cell
    movq    %r8, %r11              # current qp cell

.Lcell_loop:
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 64(%rsp)        # f = flat[i]
    xorl    %eax, %eax             # byte offset of variable v

.Lvariable_loop:
    # Load the five-cell stencil for this variable.
    movsd   (%rsi,%rax), %xmm2
    movsd   %xmm2, 0(%rsp)
    movsd   56(%rsi,%rax), %xmm2
    movsd   %xmm2, 8(%rsp)
    movsd   112(%rsi,%rax), %xmm2
    movsd   %xmm2, 16(%rsp)
    movsd   168(%rsi,%rax), %xmm2
    movsd   %xmm2, 24(%rsp)
    movsd   224(%rsi,%rax), %xmm2
    movsd   %xmm2, 32(%rsp)

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd   8(%rsp), %xmm2
    addsd   %xmm2, %xmm2
    movsd   0(%rsp), %xmm3
    subsd   %xmm2, %xmm3
    addsd   16(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3

    movsd   8(%rsp), %xmm2
    mulsd   .LC_4(%rip), %xmm2
    movsd   0(%rsp), %xmm4
    subsd   %xmm2, %xmm4
    movsd   16(%rsp), %xmm2
    mulsd   .LC_3(%rip), %xmm2
    addsd   %xmm2, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   .LC_quarter(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, 40(%rsp)

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   16(%rsp), %xmm2
    addsd   %xmm2, %xmm2
    movsd   8(%rsp), %xmm3
    subsd   %xmm2, %xmm3
    addsd   24(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3

    movsd   8(%rsp), %xmm4
    subsd   24(%rsp), %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   .LC_quarter(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, 48(%rsp)

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd   24(%rsp), %xmm2
    addsd   %xmm2, %xmm2
    movsd   16(%rsp), %xmm3
    subsd   %xmm2, %xmm3
    addsd   32(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3

    movsd   16(%rsp), %xmm2
    mulsd   .LC_3(%rip), %xmm2
    movsd   24(%rsp), %xmm4
    mulsd   .LC_4(%rip), %xmm4
    subsd   %xmm4, %xmm2
    addsd   32(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_quarter(%rip), %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 56(%rsp)

    # xmm12 = tau = abs(b1-b3)
    movsd   40(%rsp), %xmm2
    subsd   56(%rsp), %xmm2
    andpd   .LC_abs_mask(%rip), %xmm2
    movapd  %xmm2, %xmm12

    # Right-face nonlinear coefficients a1, a2, a3.
    # xmm8 = a1, xmm9 = a2, xmm10 = a3.
    movsd   40(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_1(%rip), %xmm3
    movapd  %xmm3, %xmm8

    movsd   48(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_6(%rip), %xmm3
    movapd  %xmm3, %xmm9

    movsd   56(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_3(%rip), %xmm3
    movapd  %xmm3, %xmm10

    # Denominator is 6*(a1+a2+a3).  The three polynomials below
    # are evaluated without their common factor of 1/6.
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    mulsd   .LC_6(%rip), %xmm11

    # a1*(2*s0 - 7*s1 + 11*s2)
    movsd   0(%rsp), %xmm2
    addsd   %xmm2, %xmm2
    movsd   8(%rsp), %xmm3
    mulsd   .LC_7(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movsd   16(%rsp), %xmm3
    mulsd   .LC_11(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm8, %xmm2

    # + a2*(-s1 + 5*s2 + 2*s3)
    movsd   16(%rsp), %xmm3
    mulsd   .LC_5(%rip), %xmm3
    movsd   24(%rsp), %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    subsd   8(%rsp), %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm2

    # + a3*(2*s2 + 5*s3 - s4)
    movsd   16(%rsp), %xmm3
    addsd   %xmm3, %xmm3
    movsd   24(%rsp), %xmm4
    mulsd   .LC_5(%rip), %xmm4
    addsd   %xmm4, %xmm3
    subsd   32(%rsp), %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2

    divsd   %xmm11, %xmm2
    movsd   %xmm2, 88(%rsp)

    # Left-face coefficients, using d = (0.3, 0.6, 0.1).
    movsd   40(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_3(%rip), %xmm3
    movapd  %xmm3, %xmm8

    movsd   48(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_6(%rip), %xmm3
    movapd  %xmm3, %xmm9

    movsd   56(%rsp), %xmm2
    addsd   .LC_epsilon(%rip), %xmm2
    movapd  %xmm12, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .LC_1(%rip), %xmm3
    mulsd   .LC_0_1(%rip), %xmm3
    movapd  %xmm3, %xmm10

    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    mulsd   .LC_6(%rip), %xmm11

    # a1*(-s0 + 5*s1 + 2*s2)
    movsd   8(%rsp), %xmm3
    mulsd   .LC_5(%rip), %xmm3
    movsd   16(%rsp), %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    subsd   0(%rsp), %xmm3
    mulsd   %xmm8, %xmm3
    movapd  %xmm3, %xmm2

    # + a2*(2*s1 + 5*s2 - s3)
    movsd   8(%rsp), %xmm3
    addsd   %xmm3, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   .LC_5(%rip), %xmm4
    addsd   %xmm4, %xmm3
    subsd   24(%rsp), %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm2

    # + a3*(11*s2 - 7*s3 + 2*s4)
    movsd   16(%rsp), %xmm3
    mulsd   .LC_11(%rip), %xmm3
    movsd   24(%rsp), %xmm4
    mulsd   .LC_7(%rip), %xmm4
    subsd   %xmm4, %xmm3
    movsd   32(%rsp), %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2

    divsd   %xmm11, %xmm2
    movsd   %xmm2, 96(%rsp)

    # Flattening: r = f*r + (1-f)*s2, likewise for l.
    movsd   88(%rsp), %xmm2        # r
    movsd   96(%rsp), %xmm3        # l
    movsd   16(%rsp), %xmm4        # s2
    movsd   64(%rsp), %xmm5        # f
    movsd   .LC_1(%rip), %xmm6
    subsd   %xmm5, %xmm6           # 1-f

    mulsd   %xmm5, %xmm2
    movapd  %xmm4, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm2

    mulsd   %xmm5, %xmm3
    movapd  %xmm4, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm3

    # If (r-s2)*(s2-l) <= 0, replace both values by s2.
    # An unordered comparison leaves the candidates unchanged.
    movapd  %xmm2, %xmm5
    subsd   %xmm4, %xmm5
    movapd  %xmm4, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    jp      .Lstore_faces
    ja      .Lstore_faces
    movapd  %xmm4, %xmm2
    movapd  %xmm4, %xmm3

.Lstore_faces:
    movsd   %xmm2, (%r11,%rax)     # qp = r
    movsd   %xmm3, (%r9,%rax)      # qm = l

    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lvariable_loop

    # Density floors.
    movsd   72(%rsp), %xmm0
    maxsd   (%r9), %xmm0
    movsd   %xmm0, (%r9)
    movsd   72(%rsp), %xmm0
    maxsd   (%r11), %xmm0
    movsd   %xmm0, (%r11)

    # Pressure floors (variable 4, byte offset 32).
    movsd   80(%rsp), %xmm0
    maxsd   32(%r9), %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   80(%rsp), %xmm0
    maxsd   32(%r11), %xmm0
    movsd   %xmm0, 32(%r11)

    addq    $56, %rsi              # advance stencil base by one cell
    addq    $8, %rdx
    addq    $56, %r9
    addq    $56, %r11
    decq    %rdi
    jne     .Lcell_loop

    addq    $112, %rsp
    ret
.size spark_weno, .-spark_weno

.section .rodata
.p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0
.LC_13_12:
    .double 1.083333333333333333333333333333
.LC_quarter:
    .double 0.25
.LC_epsilon:
    .double 1.0e-36
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6
.LC_1:
    .double 1.0
.LC_3:
    .double 3.0
.LC_4:
    .double 4.0
.LC_5:
    .double 5.0
.LC_6:
    .double 6.0
.LC_7:
    .double 7.0
.LC_11:
    .double 11.0

.section .note.GNU-stack,"",@progbits
