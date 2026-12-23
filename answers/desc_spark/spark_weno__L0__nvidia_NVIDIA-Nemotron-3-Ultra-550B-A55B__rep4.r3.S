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
const_m1_6:       .double -0.16666666666666666
const_11_6:       .double 1.8333333333333333
const_5_6:        .double 0.8333333333333333
abs_mask:         .quad   0x7fffffffffffffff

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    #   xmm0 = smalldens
    #   xmm1 = smallpres
    #   rcx = qm
    #   r8  = qp

    # Allocate stack frame (256 bytes, 16-byte aligned)
    subq    $256, %rsp

    # Save callee-saved registers we will use
    movq    %r12, 240(%rsp)
    movq    %r13, 248(%rsp)

    # r9 = n
    movq    %rdi, %r9
    # rdi = i = 0
    xorq    %rdi, %rdi
    # r11 = q_base = q + 56*i (points to cell i-2)
    movq    %rsi, %r11
    # r12 = qp_base = qp + 56*i
    movq    %r8, %r12
    # r13 = qm_base = qm + 56*i
    movq    %rcx, %r13
    # rdx = flat (keep)
    # xmm2 = smalldens, xmm3 = smallpres
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3

    # Load constants into xmm4..xmm15
    movsd   const_1e_36(%rip), %xmm4
    movsd   const_13_12(%rip), %xmm5
    movsd   const_0_25(%rip), %xmm6
    movsd   const_1(%rip), %xmm7
    movsd   const_2(%rip), %xmm8
    movsd   const_4(%rip), %xmm9
    movsd   const_3(%rip), %xmm10
    movsd   const_0_1(%rip), %xmm11
    movsd   const_0_6(%rip), %xmm12
    movsd   const_0_3(%rip), %xmm13
    movsd   const_2_6(%rip), %xmm14
    movsd   const_m7_6(%rip), %xmm15

.Louter:
    # Load f = flat[i]
    movsd   (%rdx,%rdi,8), %xmm0
    # 1-f
    movsd   %xmm7, %xmm1
    subsd   %xmm0, %xmm1        # xmm1 = 1-f

    # Store f and 1-f to stack for later use
    movsd   %xmm0, 96(%rsp)
    movsd   %xmm1, 104(%rsp)

    # Inner loop over v (0..6)
    xorq    %r10, %r10          # r10 = v = 0

.Linner:
    # Load s0..s4 from q
    # s0 = q[base_i + 8*v]       (cell i-2)
    # s1 = q[base_i + 56 + 8*v]  (cell i-1)
    # s2 = q[base_i + 112 + 8*v] (cell i)
    # s3 = q[base_i + 168 + 8*v] (cell i+1)
    # s4 = q[base_i + 224 + 8*v] (cell i+2)
    movsd   (%r11,%r10,8), %xmm0
    movsd   56(%r11,%r10,8), %xmm1
    movsd   112(%r11,%r10,8), %xmm2
    movsd   168(%r11,%r10,8), %xmm3
    movsd   224(%r11,%r10,8), %xmm4

    # Store s0..s4 to stack
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm0        # s1
    mulsd   %xmm8, %xmm0        # 2*s1
    movsd   0(%rsp), %xmm1      # s0
    subsd   %xmm0, %xmm1
    addsd   16(%rsp), %xmm1     # s2
    # u1 = s0 - 4*s1 + 3*s2
    movsd   0(%rsp), %xmm0      # s0
    movsd   8(%rsp), %xmm2      # s1
    mulsd   %xmm9, %xmm2        # 4*s1
    subsd   %xmm2, %xmm0
    movsd   16(%rsp), %xmm2     # s2
    mulsd   %xmm10, %xmm2       # 3*s2
    addsd   %xmm2, %xmm0
    # b1
    mulsd   %xmm1, %xmm1        # t1^2
    mulsd   %xmm0, %xmm0        # u1^2
    mulsd   %xmm5, %xmm1        # 13/12 * t1^2
    mulsd   %xmm6, %xmm0        # 0.25 * u1^2
    addsd   %xmm0, %xmm1        # b1 in xmm1
    movsd   %xmm1, 40(%rsp)     # store b1

    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    # t2 = s1 - 2*s2 + s3
    movsd   16(%rsp), %xmm0     # s2
    mulsd   %xmm8, %xmm0        # 2*s2
    movsd   8(%rsp), %xmm1      # s1
    subsd   %xmm0, %xmm1
    addsd   24(%rsp), %xmm1     # s3
    # u2 = s1 - s3
    movsd   8(%rsp), %xmm0      # s1
    subsd   24(%rsp), %xmm0     # s3
    # b2
    mulsd   %xmm1, %xmm1
    mulsd   %xmm0, %xmm0
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm1        # b2 in xmm1
    movsd   %xmm1, 48(%rsp)     # store b2

    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    # t3 = s2 - 2*s3 + s4
    movsd   24(%rsp), %xmm0     # s3
    mulsd   %xmm8, %xmm0        # 2*s3
    movsd   16(%rsp), %xmm1     # s2
    subsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1     # s4
    # u3 = 3*s2 - 4*s3 + s4
    movsd   16(%rsp), %xmm0     # s2
    mulsd   %xmm10, %xmm0       # 3*s2
    movsd   24(%rsp), %xmm2     # s3
    mulsd   %xmm9, %xmm2        # 4*s3
    subsd   %xmm2, %xmm0
    addsd   32(%rsp), %xmm0     # s4
    # b3
    mulsd   %xmm1, %xmm1
    mulsd   %xmm0, %xmm0
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm1        # b3 in xmm1
    movsd   %xmm1, 56(%rsp)     # store b3

    # Load b1, b2, b3
    movsd   40(%rsp), %xmm0     # b1
    movsd   48(%rsp), %xmm1     # b2
    movsd   56(%rsp), %xmm2     # b3

    # tau = |b1 - b3|
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3
    andpd   abs_mask(%rip), %xmm3   # tau in xmm3

    # b1 = 1 + tau/(b1+1e-36)
    movsd   %xmm0, %xmm5        # xmm5 = b1
    addsd   const_1e_36(%rip), %xmm5  # xmm5 += 1e-36
    movsd   %xmm3, %xmm6        # xmm6 = tau
    divsd   %xmm5, %xmm6        # xmm6 = tau / (b1+1e-36)
    addsd   %xmm7, %xmm6        # xmm6 = 1.0 + ...
    movsd   %xmm6, 40(%rsp)     # store new b1

    # b2 = 1 + tau/(b2+1e-36)
    movsd   %xmm1, %xmm5        # xmm5 = b2
    addsd   const_1e_36(%rip), %xmm5
    movsd   %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 48(%rsp)     # store new b2

    # b3 = 1 + tau/(b3+1e-36)
    movsd   %xmm2, %xmm5        # xmm5 = b3
    addsd   const_1e_36(%rip), %xmm5
    movsd   %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 56(%rsp)     # store new b3

    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd   40(%rsp), %xmm0
    mulsd   %xmm11, %xmm0         # 0.1
    movsd   %xmm0, 64(%rsp)       # a1
    movsd   48(%rsp), %xmm0
    mulsd   %xmm12, %xmm0         # 0.6
    movsd   %xmm0, 72(%rsp)       # a2
    movsd   56(%rsp), %xmm0
    mulsd   %xmm13, %xmm0         # 0.3
    movsd   %xmm0, 80(%rsp)       # a3

    # inv = 1/(a1+a2+a3)
    movsd   64(%rsp), %xmm0
    addsd   72(%rsp), %xmm0
    addsd   80(%rsp), %xmm0
    movsd   %xmm7, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 88(%rsp)       # inv

    # Reload s0..s4
    movsd   0(%rsp), %xmm0        # s0
    movsd   8(%rsp), %xmm1        # s1
    movsd   16(%rsp), %xmm2       # s2
    movsd   24(%rsp), %xmm3       # s3
    movsd   32(%rsp), %xmm4       # s4

    # Compute up = inv * ( a1*(2/6*s0 -7/6*s1 +11/6*s2)
    #                      + a2*(-1/6*s1 +5/6*s2 +2/6*s3)
    #                      + a3*(2/6*s2 +5/6*s3 -1/6*s4) )
    # term1
    movsd   %xmm0, %xmm5          # s0
    mulsd   %xmm14, %xmm5         # 2/6
    movsd   %xmm1, %xmm6          # s1
    mulsd   const_m7_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6          # s2
    mulsd   const_11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5          # comb1 in xmm5
    movsd   64(%rsp), %xmm6       # a1
    mulsd   %xmm6, %xmm5          # term1 in xmm5

    # term2
    movsd   %xmm1, %xmm6          # s1
    mulsd   const_m1_6(%rip), %xmm6
    movsd   %xmm2, %xmm7          # s2
    mulsd   const_5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7          # s3
    mulsd   %xmm14, %xmm7         # 2/6
    addsd   %xmm7, %xmm6          # comb2 in xmm6
    movsd   72(%rsp), %xmm7       # a2
    mulsd   %xmm7, %xmm6          # term2 in xmm6
    addsd   %xmm6, %xmm5          # xmm5 = term1+term2

    # term3
    movsd   %xmm2, %xmm6          # s2
    mulsd   %xmm14, %xmm6         # 2/6
    movsd   %xmm3, %xmm7          # s3
    mulsd   const_5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7          # s4
    mulsd   const_m1_6(%rip), %xmm7
    addsd   %xmm7, %xmm6          # comb3 in xmm6
    movsd   80(%rsp), %xmm7       # a3
    mulsd   %xmm7, %xmm6          # term3 in xmm6
    addsd   %xmm6, %xmm5          # xmm5 = sum

    # up = inv * sum
    movsd   88(%rsp), %xmm6       # inv
    mulsd   %xmm6, %xmm5
    # up = f*up + (1-f)*s2
    movsd   96(%rsp), %xmm6       # f
    mulsd   %xmm6, %xmm5
    movsd   104(%rsp), %xmm6      # 1-f
    mulsd   %xmm2, %xmm6          # s2
    addsd   %xmm6, %xmm5          # up in xmm5

    # Compute um = inv * ( a1*(-1/6*s0 +5/6*s1 +2/6*s2)
    #                      + a2*(2/6*s1 +5/6*s2 -1/6*s3)
    #                      + a3*(11/6*s2 -7/6*s3 +2/6*s4) )
    # term1_um
    movsd   %xmm0, %xmm6          # s0
    mulsd   const_m1_6(%rip), %xmm6
    movsd   %xmm1, %xmm7          # s1
    mulsd   const_5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7          # s2
    mulsd   %xmm14, %xmm7         # 2/6
    addsd   %xmm7, %xmm6          # comb1_um in xmm6
    movsd   64(%rsp), %xmm7       # a1
    mulsd   %xmm7, %xmm6          # term1_um in xmm6

    # term2_um
    movsd   %xmm1, %xmm7          # s1
    mulsd   %xmm14, %xmm7         # 2/6
    movsd   %xmm2, %xmm0          # s2
    mulsd   const_5_6(%rip), %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm3, %xmm0          # s3
    mulsd   const_m1_6(%rip), %xmm0
    addsd   %xmm0, %xmm7          # comb2_um in xmm7
    movsd   72(%rsp), %xmm0       # a2
    mulsd   %xmm0, %xmm7          # term2_um in xmm7
    addsd   %xmm7, %xmm6          # xmm6 = term1+term2

    # term3_um
    movsd   %xmm2, %xmm7          # s2
    mulsd   const_11_6(%rip), %xmm7
    movsd   %xmm3, %xmm0          # s3
    mulsd   const_m7_6(%rip), %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm4, %xmm0          # s4
    mulsd   %xmm14, %xmm0         # 2/6
    addsd   %xmm0, %xmm7          # comb3_um in xmm7
    movsd   80(%rsp), %xmm0       # a3
    mulsd   %xmm0, %xmm7          # term3_um in xmm7
    addsd   %xmm7, %xmm6          # xmm6 = sum

    # um = inv * sum
    movsd   88(%rsp), %xmm7       # inv
    mulsd   %xmm7, %xmm6
    # um = f*um + (1-f)*s2
    movsd   96(%rsp), %xmm7       # f
    mulsd   %xmm7, %xmm6
    movsd   104(%rsp), %xmm7      # 1-f
    mulsd   %xmm2, %xmm7          # s2
    addsd   %xmm7, %xmm6          # um in xmm6

    # Conditional: if ((up-s2)*(s2-um) <= 0) up=um=s2
    movsd   %xmm5, %xmm7          # up
    subsd   %xmm2, %xmm7          # up - s2
    movsd   %xmm2, %xmm0          # s2
    subsd   %xmm6, %xmm0          # s2 - um
    mulsd   %xmm0, %xmm7          # product in xmm7
    xorpd   %xmm0, %xmm0          # zero
    ucomisd %xmm0, %xmm7          # compare 0 and product
    jp      .Lcond_false          # unordered -> false
    jae     .Lcond_true           # product <= 0 -> true
    jmp     .Lcond_false

.Lcond_true:
    movsd   %xmm2, %xmm5          # up = s2
    movsd   %xmm2, %xmm6          # um = s2

.Lcond_false:
    # Store up to qp[7*i+v] = qp_base + 8*v
    leaq    (%r12,%r10,8), %rax
    movsd   %xmm5, (%rax)

    # Store um to qm[7*i+v] = qm_base + 8*v
    leaq    (%r13,%r10,8), %rax
    movsd   %xmm6, (%rax)

    # Next v
    incq    %r10
    cmpq    $7, %r10
    jne     .Linner

    # After inner loop, apply smalldens/smallpres to DENS (v=0) and PRES (v=4) for qp and qm
    # qp base for cell i: r12
    movsd   (%r12), %xmm0         # DENS
    ucomisd %xmm2, %xmm0
    ja      .Lskip_qp_dens
    movsd   %xmm2, (%r12)
.Lskip_qp_dens:
    movsd   32(%r12), %xmm0       # PRES (offset 4*8=32)
    ucomisd %xmm3, %xmm0
    ja      .Lskip_qp_pres
    movsd   %xmm3, 32(%r12)
.Lskip_qp_pres:

    # qm base for cell i: r13
    movsd   (%r13), %xmm0
    ucomisd %xmm2, %xmm0
    ja      .Lskip_qm_dens
    movsd   %xmm2, (%r13)
.Lskip_qm_dens:
    movsd   32(%r13), %xmm0
    ucomisd %xmm3, %xmm0
    ja      .Lskip_qm_pres
    movsd   %xmm3, 32(%r13)
.Lskip_qm_pres:

    # Next i
    addq    $56, %r11             # q_base += 56
    addq    $56, %r12             # qp_base += 56
    addq    $56, %r13             # qm_base += 56
    incq    %rdi
    cmpq    %r9, %rdi
    jne     .Louter

    # Restore callee-saved registers
    movq    240(%rsp), %r12
    movq    248(%rsp), %r13

    # Deallocate stack frame
    addq    $256, %rsp

    ret
.size spark_weno, .-spark_weno
