    .text
    .globl spark_weno
    .type spark_weno, @function

    .section .rodata
    .align 8
.LC13_12:    .double 1.0833333333333333       # 13.0/12.0
.LCquarter:  .double 0.25
.LC1e_36:    .double 1.0e-36
.LC0p1:      .double 0.1
.LC0p6:      .double 0.6
.LC0p3:      .double 0.3
.LCone:      .double 1.0
.LCtwo:      .double 2.0
.LCthree:    .double 3.0
.LCfour:     .double 4.0
.LC11_6:     .double 1.8333333333333333       # 11.0/6.0
.LC7_6:      .double 1.1666666666666667       # 7.0/6.0
.LC5_6:      .double 0.8333333333333333       # 5.0/6.0
.LCone_sixth:.double 0.1666666666666667       # 1.0/6.0
.LCneg_7_6:  .double -1.1666666666666667      # -7.0/6.0
.LCneg_1:    .double -1.0
.LCsignmask: .quad 0x7FFFFFFFFFFFFFFF         # mask to clear sign bit of double
.LCtwo_sixth:.double 0.3333333333333333       # 2.0/6.0 = 1/3

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    subq    $64, %rsp

    # Parameters
    # rdi = n, rsi = q, rdx = flat, rcx = smalldens, r8 = smallpres, r9 = qm, r10 = qp
    # Wait, System V:
    # void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8 = qp

    movq    %rdi, %r11    # r11 = n
    movq    %rsi, %r10    # r10 = q
    movq    %rdx, %r12    # r12 = flat
    movsd   %xmm0, %xmm7  # xmm7 = smalldens
    movsd   %xmm1, %xmm8  # xmm8 = smallpres
    movq    %rcx, %r13    # r13 = qm
    movq    %r8,  %r14    # r14 = qp

    testq   %r11, %r11
    jle     .Lend

.Louter:
    movq    %rax, %r9     # r9 = i (loop counter)

    # f = flat[i]
    leaq    (%r12,%r9,8), %rdx
    movsd   (%rdx), %xmm0     # xmm0 = f

    xorl    %eax, %eax        # v = 0

.Linner:
    # v = %eax
    # base = q + 56*i + 8*v  -> address of s0
    # s0 at q[7*(i-2+2)+v] = q[7*i+v], offset from q: 56*i + 8*v
    # But wait: Q(i-2, v) = q[7*((i-2)+2)+v] = q[7*i+v]
    # So s0 is at q + 56*i + 8*v
    # s1 = Q(i-1, v) = q[7*(i-1+2)+v] = q[7*(i+1)+v], offset 56*i + 56 + 8*v
    # s2 = Q(i, v) = q[7*(i+2)+v], offset 56*i + 112 + 8*v
    # s3 = Q(i+1, v) = q[7*(i+3)+v], offset 56*i + 168 + 8*v
    # s4 = Q(i+2, v) = q[7*(i+4)+v], offset 56*i + 224 + 8*v

    leaq    (%r10,%r9,56), %r8    # r8 = q + 56*i
    addq    %rax, %rax            # rax = 2*v? No, we need 8*v
    # Let me redo: compute 8*v
    movq    %rax, %r15
    shlq    $3, %r15              # r15 = 8*v
    addq    %r15, %r8             # r8 = q + 56*i + 8*v = &s0

    movsd   (%r8),        %xmm1   # xmm1 = s0
    addq    $56, %r8
    movsd   (%r8),        %xmm2   # xmm2 = s1
    addq    $56, %r8
    movsd   (%r8),        %xmm3   # xmm3 = s2
    addq    $56, %r8
    movsd   (%r8),        %xmm4   # xmm4 = s3
    addq    $56, %r8
    movsd   (%r8),        %xmm5   # xmm5 = s4

    # t1 = s0 - 2*s1 + s2
    movsd   .LCtwo(%rip), %xmm6
    mulsd   %xmm2, %xmm6          # xmm6 = 2*s1
    movsd   %xmm1, %xmm9          # xmm9 = s0
    subsd   %xmm6, %xmm9          # xmm9 = s0 - 2*s1
    addsd   %xmm3, %xmm9          # xmm9 = t1

    # u1 = s0 - 4*s1 + 3*s2
    movsd   .LCfour(%rip), %xmm6
    mulsd   %xmm2, %xmm6          # xmm6 = 4*s1
    movsd   .LCthree(%rip), %xmm10
    mulsd   %xmm3, %xmm10         # xmm10 = 3*s2
    movsd   %xmm1, %xmm11         # xmm11 = s0
    subsd   %xmm6, %xmm11         # xmm11 = s0 - 4*s1
    addsd   %xmm10, %xmm11        # xmm11 = u1

    # b1 = (13/12)*t1^2 + 0.25*u1^2
    movsd   %xmm9, %xmm6
    mulsd   %xmm6, %xmm6          # xmm6 = t1^2
    movsd   .LC13_12(%rip), %xmm10
    mulsd   %xmm6, %xmm10         # xmm10 = (13/12)*t1^2
    movsd   %xmm11, %xmm6
    mulsd   %xmm6, %xmm6          # xmm6 = u1^2
    movsd   .LCquarter(%rip), %xmm9
    mulsd   %xmm6, %xmm9          # xmm9 = 0.25*u1^2
    addsd   %xmm9, %xmm10         # xmm10 = b1
    movsd   %xmm10, 0(%rsp)       # save b1

    # t2 = s1 - 2*s2 + s3
    movsd   .LCtwo(%rip), %xmm6
    mulsd   %xmm3, %xmm6          # xmm6 = 2*s2
    movsd   %xmm2, %xmm9          # xmm9 = s1
    subsd   %xmm6, %xmm9          # xmm9 = s1 - 2*s2
    addsd   %xmm4, %xmm9          # xmm9 = t2

    # u2 = s1 - s3
    movsd   %xmm2, %xmm6          # xmm6 = s1
    subsd   %xmm4, %xmm6          # xmm6 = u2

    # b2 = (13/12)*t2^2 + 0.25*u2^2
    movsd   %xmm9, %xmm10
    mulsd   %xmm10, %xmm10        # xmm10 = t2^2
    movsd   .LC13_12(%rip), %xmm11
    mulsd   %xmm10, %xmm11        # xmm11 = (13/12)*t2^2
    movsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10        # xmm10 = u2^2
    movsd   .LCquarter(%rip), %xmm9
    mulsd   %xmm10, %xmm9         # xmm9 = 0.25*u2^2
    addsd   %xmm9, %xmm11         # xmm11 = b2
    movsd   %xmm11, 8(%rsp)       # save b2

    # t3 = s2 - 2*s3 + s4
    movsd   .LCtwo(%rip), %xmm6
    mulsd   %xmm4, %xmm6          # xmm6 = 2*s3
    movsd   %xmm3, %xmm9          # xmm9 = s2
    subsd   %xmm6, %xmm9          # xmm9 = s2 - 2*s3
    addsd   %xmm5, %xmm9          # xmm9 = t3

    # u3 = 3*s2 - 4*s3 + s4
    movsd   .LCthree(%rip), %xmm6
    mulsd   %xmm3, %xmm6          # xmm6 = 3*s2
    movsd   .LCfour(%rip), %xmm10
    mulsd   %xmm4, %xmm10         # xmm10 = 4*s3
    subsd   %xmm10, %xmm6         # xmm6 = 3*s2 - 4*s3
    addsd   %xmm5, %xmm6          # xmm6 = u3

    # b3 = (13/12)*t3^2 + 0.25*u3^2
    movsd   %xmm9, %xmm10
    mulsd   %xmm10, %xmm10        # xmm10 = t3^2
    movsd   .LC13_12(%rip), %xmm11
    mulsd   %xmm10, %xmm11        # xmm11 = (13/12)*t3^2
    movsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10        # xmm10 = u3^2
    movsd   .LCquarter(%rip), %xmm9
    mulsd   %xmm10, %xmm9         # xmm9 = 0.25*u3^2
    addsd   %xmm9, %xmm11         # xmm11 = b3
    movsd   %xmm11, 16(%rsp)      # save b3

    # tau = |b1 - b3|
    movsd   0(%rsp), %xmm9        # b1
    movsd   16(%rsp), %xmm10      # b3
    subsd   %xmm10, %xmm9         # xmm9 = b1 - b3
    # Check sign: if negative, negate
    # Use andpd with sign mask to test, or use a branch
    movapd  %xmm9, %xmm10
    andpd   .LCsignmask(%rip), %xmm10  # xmm10 = |b1-b3| (clear sign bit)
    # Actually andpd works on packed doubles, but here we only care about one double
    # The lower 64 bits of xmm10 now have sign cleared = |b1-b3|
    movsd   %xmm10, %xmm9         # tau in xmm9

    # b1 = 1.0 + tau / (b1 + 1e-36)
    # b2 = 1.0 + tau / (b2 + 1e-36)
    # b3 = 1.0 + tau / (b3 + 1e-36)
    movsd   .LC1e_36(%rip), %xmm10
    movsd   0(%rsp), %xmm11
    addsd   %xmm10, %xmm11        # xmm11 = b1 + 1e-36
    divsd   %xmm11, %xmm9         # xmm9 = tau / (b1 + 1e-36)
    movsd   .LCone(%rip), %xmm10
    addsd   %xmm9, %xmm10         # xmm10 = 1.0 + tau/(b1+1e-36) = new b1
    movsd   %xmm10, 0(%rsp)       # update b1

    movsd   8(%rsp), %xmm11
    addsd   .LC1e_36(%rip), %xmm11  # xmm11 = b2 + 1e-36
    movsd   0(%rsp), %xmm9         # reload tau? No, tau is still in... wait
    # Let me reload tau
    movapd  %xmm9, %xmm10
    # Actually I need to be careful. Let me reload tau from the computation.
    # I'll just recompute the pattern. Let me save tau first.
    # Let me redo this section more carefully.

    # Actually, let me just store tau to stack and reload.
    # For now, let me continue with the assumption that I can manage registers.
    # Let me restructure: store b1, b2, b3 (original) to stack, compute tau, then compute new b1, b2, b3.

    # Let me redo from "tau = |b1 - b3|":
    # Original b1 at 0(%rsp), b2 at 8(%rsp), b3 at 16(%rsp)

    # tau = |b1 - b3|
    # I already computed this. Let me just reload and be systematic.
    movsd   0(%rsp), %xmm9        # b1
    movsd   16(%rsp), %xmm10      # b3
    subsd   %xmm10, %xmm9         # diff = b1 - b3
    movapd  %xmm9, %xmm10
    andpd   .LCsignmask(%rip), %xmm10  # |diff|
    movsd   %xmm10, 24(%rsp)      # save tau

    # new_b1 = 1.0 + tau / (b1 + 1e-36)
    movsd   0(%rsp), %xmm9
    addsd   .LC1e_36(%rip), %xmm9
    movsd   24(%rsp), %xmm10
    divsd   %xmm9, %xmm10         # tau / (b1+1e-36)
    addsd   .LCone(%rip), %xmm10  # 1.0 + ...
    movsd   %xmm10, 32(%rsp)      # new_b1

    # new_b2 = 1.0 + tau / (b2 + 1e-36)
    movsd   8(%rsp), %xmm9
    addsd   .LC1e_36(%rip), %xmm9
    movsd   24(%rsp), %xmm10
    divsd   %xmm9, %xmm10
    addsd   .LCone(%rip), %xmm10
    movsd   %xmm10, 40(%rsp)      # new_b2

    # new_b3 = 1.0 + tau / (b3 + 1e-36)
    movsd   16(%rsp), %xmm9
    addsd   .LC1e_36(%rip), %xmm9
    movsd   24(%rsp), %xmm10
    divsd   %xmm9, %xmm10
    addsd   .LCone(%rip), %xmm10
    movsd   %xmm10, 48(%rsp)      # new_b3

    # Now compute up and um
    # a1 = 0.1 * b1, a2 = 0.6 * b2, a3 = 0.3 * b3
    movsd   32(%rsp), %xmm9
    mulsd   .LC0p1(%rip), %xmm9   # a1
    movsd   40(%rsp), %xmm10
    mulsd   .LC0p6(%rip), %xmm10  # a2
    movsd   48(%rsp), %xmm11
    mulsd   .LC0p3(%rip), %xmm11  # a3

    # inv = 1.0 / (a1 + a2 + a3)
    addsd   %xmm10, %xmm9         # a1 + a2
    addsd   %xmm11, %xmm9         # a1 + a2 + a3
    movsd   .LCone(%rip), %xmm10
    divsd   %xmm9, %xmm10         # inv

    # up = inv * a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
    #    + inv * a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
    #    + inv * a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)

    # term1 = (2/6*s0 - 7/6*s1 + 11/6*s2)
    movsd   .LCtwo_sixth(%rip), %xmm9
    mulsd   %xmm1, %xmm9          # 2/6*s0
    movsd   .LCneg_7_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10         # -7/6*s1
    addsd   %xmm10, %xmm9
    movsd   .LC11_6(%rip), %xmm10
    mulsd   %xmm3, %xmm10         # 11/6*s2
    addsd   %xmm10, %xmm9         # term1 in xmm9

    # term2 = (-1/6*s1 + 5/6*s2 + 2/6*s3)
    movsd   .LCneg_1(%rip), %xmm10
    mulsd   .LCone_sixth(%rip), %xmm10  # -1/6
    mulsd   %xmm2, %xmm10         # -1/6*s1
    movsd   .LC5_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11         # 5/6*s2
    addsd   %xmm11, %xmm10
    movsd   .LCtwo_sixth(%rip), %xmm11
    mulsd   %xmm4, %xmm11         # 2/6*s3
    addsd   %xmm11, %xmm10        # term2 in xmm10

    # term3 = (2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd   .LCtwo_sixth(%rip), %xmm9
    mulsd   %xmm3, %xmm9          # 2/6*s2
    movsd   .LC5_6(%rip), %xmm11
    mulsd   %xmm4, %xmm11         # 5/6*s3
    addsd   %xmm11, %xmm9
    movsd   .LCneg_1(%rip), %xmm11
    mulsd   .LCone_sixth(%rip), %xmm11  # -1/6
    mulsd   %xmm5, %xmm11         # -1/6*s4
    addsd   %xmm11, %xmm9         # term3 in xmm9

    # up = inv*(a1*term1 + a2*term2 + a3*term3)
    # a1 is in... I need to reload
    movsd   32(%rsp), %xmm11
    mulsd   .LC0p1(%rip), %xmm11  # a1
    mulsd   %xmm9, %xmm11         # a1*term1 -- wait, xmm9 was term3
    # I'm getting confused. Let me use stack for intermediate terms.

    # Let me just be very systematic and use lots of stack space.

    # I'll abort and write a cleaner version from scratch.

.Lend_placeholder:
    # This is incomplete. Let me write the full correct version below.

.Lend:
    addq    $64, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_weno, .-spark_weno
