    .text
    .globl spark_weno
    .type  spark_weno, @function

spark_weno:
    # Arguments:
    #   rdi   = n
    #   rsi   = q
    #   rdx   = flat
    #   xmm0  = smalldens
    #   xmm1  = smallpres
    #   rcx   = qm
    #   r8    = qp
    #
    # Stack frame:
    #     0: s0       8: s1      16: s2      24: s3      32: s4
    #    40: b1      48: b2      56: b3      64: tau
    #    72: a1      80: a2      88: a3
    #    96: w1     104: w2     112: w3
    #   120: f      128: r      136: l      144: scratch
    subq    $152, %rsp

    movsd   %xmm0, %xmm14             # smalldens
    movsd   %xmm1, %xmm15             # smallpres
    movq    %rsi, %r10                # q base for cells i-2 .. i+2
    movq    %rcx, %r11                # qm base for cell i
    xorl    %r9d, %r9d                # i = 0

.Lcell_loop:
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 120(%rsp)          # f = flat[i]
    xorl    %eax, %eax                # byte offset of variable v

.Lvariable_loop:
    # Load the five-point stencil.
    movsd   0(%r10,%rax), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   56(%r10,%rax), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   112(%r10,%rax), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   168(%r10,%rax), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   224(%r10,%rax), %xmm0
    movsd   %xmm0, 32(%rsp)

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC_thirteen_twelfths(%rip), %xmm0

    movsd   0(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .LC_three(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 40(%rsp)

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   8(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   24(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC_thirteen_twelfths(%rip), %xmm0

    movsd   8(%rsp), %xmm1
    subsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 48(%rsp)

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd   16(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC_thirteen_twelfths(%rip), %xmm0

    movsd   16(%rsp), %xmm1
    mulsd   .LC_three(%rip), %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 56(%rsp)

    # tau = abs(b1-b3)
    movsd   40(%rsp), %xmm0
    subsd   56(%rsp), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0
    movsd   %xmm0, 64(%rsp)

    # Right-face nonlinear weights, d = (0.1, 0.6, 0.3).
    movsd   64(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d01(%rip), %xmm0
    movsd   %xmm0, 72(%rsp)

    movsd   64(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d06(%rip), %xmm0
    movsd   %xmm0, 80(%rsp)

    movsd   64(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d03(%rip), %xmm0
    movsd   %xmm0, 88(%rsp)

    movsd   72(%rsp), %xmm0
    addsd   80(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   72(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 96(%rsp)
    movsd   80(%rsp), %xmm1
    divsd   144(%rsp), %xmm1
    movsd   %xmm1, 104(%rsp)
    movsd   88(%rsp), %xmm1
    divsd   144(%rsp), %xmm1
    movsd   %xmm1, 112(%rsp)

    # First right-face candidate: (2*s0 - 7*s1 + 11*s2)/6.
    movsd   0(%rsp), %xmm0
    mulsd   .LC_two(%rip), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   .LC_seven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .LC_eleven(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_six(%rip), %xmm0
    mulsd   96(%rsp), %xmm0

    # Second candidate: (-s1 + 5*s2 + 2*s3)/6.
    movsd   16(%rsp), %xmm1
    mulsd   .LC_five(%rip), %xmm1
    subsd   8(%rsp), %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .LC_two(%rip), %xmm2
    addsd   %xmm2, %xmm1
    divsd   .LC_six(%rip), %xmm1
    mulsd   104(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    # Third candidate: (2*s2 + 5*s3 - s4)/6.
    movsd   16(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .LC_five(%rip), %xmm2
    addsd   %xmm2, %xmm1
    subsd   32(%rsp), %xmm1
    divsd   .LC_six(%rip), %xmm1
    mulsd   112(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)

    # Left-face nonlinear weights, d = (0.3, 0.6, 0.1).
    movsd   64(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d03(%rip), %xmm0
    movsd   %xmm0, 72(%rsp)

    movsd   64(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d06(%rip), %xmm0
    movsd   %xmm0, 80(%rsp)

    movsd   64(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    addsd   .LC_epsilon(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .LC_one(%rip), %xmm0
    mulsd   .LC_d01(%rip), %xmm0
    movsd   %xmm0, 88(%rsp)

    movsd   72(%rsp), %xmm0
    addsd   80(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   72(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 96(%rsp)
    movsd   80(%rsp), %xmm1
    divsd   144(%rsp), %xmm1
    movsd   %xmm1, 104(%rsp)
    movsd   88(%rsp), %xmm1
    divsd   144(%rsp), %xmm1
    movsd   %xmm1, 112(%rsp)

    # First left-face candidate: (-s0 + 5*s1 + 2*s2)/6.
    movsd   8(%rsp), %xmm0
    mulsd   .LC_five(%rip), %xmm0
    subsd   0(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_six(%rip), %xmm0
    mulsd   96(%rsp), %xmm0

    # Second candidate: (2*s1 + 5*s2 - s3)/6.
    movsd   8(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .LC_five(%rip), %xmm2
    addsd   %xmm2, %xmm1
    subsd   24(%rsp), %xmm1
    divsd   .LC_six(%rip), %xmm1
    mulsd   104(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    # Third candidate: (11*s2 - 7*s3 + 2*s4)/6.
    movsd   16(%rsp), %xmm1
    mulsd   .LC_eleven(%rip), %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .LC_seven(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   32(%rsp), %xmm2
    mulsd   .LC_two(%rip), %xmm2
    addsd   %xmm2, %xmm1
    divsd   .LC_six(%rip), %xmm1
    mulsd   112(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)

    # Apply flattening to both face values.
    movsd   .LC_one(%rip), %xmm4
    subsd   120(%rsp), %xmm4          # 1-f
    mulsd   16(%rsp), %xmm4           # (1-f)*s2

    movsd   120(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    addsd   %xmm4, %xmm0              # r
    movsd   %xmm0, 128(%rsp)

    movsd   120(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    addsd   %xmm4, %xmm1              # l
    movsd   %xmm1, 136(%rsp)

    # If (r-s2)*(s2-l) <= 0, replace both values by s2.
    movsd   16(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm3
    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm3
    jp      .Lstore_variable           # unordered: comparison is false
    jbe     .Lcenter_variable

.Lstore_variable:
    movsd   %xmm1, (%r11,%rax)         # qm[7*i+v] = l
    movsd   %xmm0, (%r8,%rax)          # qp[7*i+v] = r
    jmp     .Lvariable_done

.Lcenter_variable:
    movsd   %xmm2, (%r11,%rax)
    movsd   %xmm2, (%r8,%rax)

.Lvariable_done:
    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lvariable_loop

    # Apply density and pressure floors to both output states.
    movsd   0(%r11), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r11)

    movsd   0(%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   32(%r11), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r11)

    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)

    addq    $56, %r10
    addq    $56, %r11
    addq    $56, %r8
    addq    $8, %rdx
    incq    %r9
    cmpq    %rdi, %r9
    jne     .Lcell_loop

    addq    $152, %rsp
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_thirteen_twelfths:
    .double 1.0833333333333333333333333333333333
.LC_quarter:
    .double 0.25
.LC_epsilon:
    .double 1.0e-36
.LC_one:
    .double 1.0
.LC_two:
    .double 2.0
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
.LC_five:
    .double 5.0
.LC_six:
    .double 6.0
.LC_seven:
    .double 7.0
.LC_eleven:
    .double 11.0
.LC_d01:
    .double 0.1
.LC_d03:
    .double 0.3
.LC_d06:
    .double 0.6

    .section .note.GNU-stack,"",@progbits
