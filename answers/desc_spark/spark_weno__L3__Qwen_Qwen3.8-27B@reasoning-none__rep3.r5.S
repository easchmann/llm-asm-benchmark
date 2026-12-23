    .text
    .globl spark_weno
    .type  spark_weno, @function

    .section .rodata
    .align 8
.Lc1312:    .double 1.08333333333333333333333333333333333e+00
.Lc025:     .double 2.5e-01
.Lc1e36:    .double 1.0e-36
.Lc01:      .double 1.0e-01
.Lc06:      .double 6.0e-01
.Lc03:      .double 3.0e-01
.Lc2:       .double 2.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc1:       .double 1.0
.Lc3:       .double 3.0
.Lneg1:     .double -1.0
.Lc0:       .double 0.0

    .text

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $512, %rsp

    # Parameters (System V):
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, r9 = qm, [rsp+8 after rbp] = qp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # q
    movq    %rdx, %r14        # flat
    movq    %r9, %r15         # qm
    movq    8(%rbp), %rbx     # qp

    # Store smalldens and smallpres
    movsd   %xmm0, -40(%rbp)  # smalldens
    movsd   %xmm1, -48(%rbp)  # smallpres

    xorl    %eax, %eax        # i = 0

.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_done

    # rax = i
    # Load flat[i]
    movsd   (%r14,%rax,8), %xmm15

    # We'll process each variable v = 0..6
    xorl    %ecx, %ecx

.L_v_loop:
    cmpl    $7, %ecx
    jge     .L_next_cell

    # v = ecx
    leaq    (%ecx,%ecx), %rdx
    shll    $3, %edx           # edx = v*8

    # Compute base pointer: q + 56*i
    leaq    (%r13,%rax,8), %r10
    imulq   $7, %r10

    # Load s0..s4 for variable v
    # s0 = cell i-2, offset 0
    # s1 = cell i-1, offset 56
    # s2 = cell i,   offset 112
    # s3 = cell i+1, offset 168
    # s4 = cell i+2, offset 224

    movsd   (%r10,%rdx), %xmm0        # s0
    movsd   56(%r10,%rdx), %xmm1      # s1
    movsd   112(%r10,%rdx), %xmm2     # s2
    movsd   168(%r10,%rdx), %xmm3     # s3
    movsd   224(%r10,%rdx), %xmm4     # s4

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # tmp1 = s0 - 2*s1 + s2
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    movsd   .Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm2, %xmm5
    # tmp1^2
    mulsd   %xmm5, %xmm5
    # 13/12 * tmp1^2
    movsd   .Lc1312, %xmm6
    mulsd   %xmm6, %xmm5

    # tmp2 = s0 - 4*s1 + 3*s2
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    movsd   .Lc4, %xmm8
    mulsd   %xmm7, %xmm8
    subsd   %xmm8, %xmm6
    movsd   %xmm2, %xmm7
    movsd   .Lc3, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm6
    # tmp2^2
    mulsd   %xmm6, %xmm6
    # 1/4 * tmp2^2
    movsd   .Lc025, %xmm7
    mulsd   %xmm7, %xmm6
    # b1 = ... + ...
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -64(%rbp)   # b1

    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # tmp1 = s1 - 2*s2 + s3
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    movsd   .Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1312, %xmm6
    mulsd   %xmm6, %xmm5

    # tmp2 = s1 - s3
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc025, %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -72(%rbp)   # b2

    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    # tmp1 = s2 - 2*s3 + s4
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    movsd   .Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1312, %xmm6
    mulsd   %xmm6, %xmm5

    # tmp2 = 3*s2 - 4*s3 + s4
    movsd   %xmm2, %xmm6
    movsd   .Lc3, %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm8
    movsd   .Lc4, %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc025, %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -80(%rbp)   # b3

    # Load b1, b2, b3
    movsd   -64(%rbp), %xmm5    # b1
    movsd   -72(%rbp), %xmm6    # b2
    movsd   -80(%rbp), %xmm7    # b3

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    ucomisd %xmm8, %xmm7
    jae     .L_tau_pos
    xorpd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
.L_tau_pos:
    # xmm8 = tau

    # c_k = 1 + tau / (b_k + 1e-36)
    # c1
    movsd   %xmm5, %xmm9
    movsd   .Lc1e36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    movsd   .Lc1, %xmm9
    addsd   %xmm10, %xmm9       # c1
    movsd   %xmm9, %xmm11

    # c2
    movsd   %xmm6, %xmm9
    movsd   .Lc1e36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    movsd   .Lc1, %xmm9
    addsd   %xmm10, %xmm9       # c2
    movsd   %xmm9, %xmm12

    # c3
    movsd   %xmm7, %xmm9
    movsd   .Lc1e36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    movsd   .Lc1, %xmm9
    addsd   %xmm10, %xmm9       # c3
    movsd   %xmm9, %xmm13

    # Right face: weights proportional to 0.1*c1, 0.6*c2, 0.3*c3
    # Candidates: (2*s0-7*s1+11*s2)/6, (-s1+5*s2+2*s3)/6, (2*s2+5*s3-s4)/6

    # d0 = 2*s0 - 7*s1 + 11*s2
    movsd   %xmm0, %xmm8
    movsd   .Lc2, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm1, %xmm9
    movsd   .Lc7, %xmm10
    mulsd   %xmm10, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    movsd   .Lc11, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -88(%rbp)

    # d1 = -s1 + 5*s2 + 2*s3
    movsd   %xmm1, %xmm8
    movsd   .Lneg1, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    movsd   .Lc5, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    movsd   .Lc2, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -96(%rbp)

    # d2 = 2*s2 + 5*s3 - s4
    movsd   %xmm2, %xmm8
    movsd   .Lc2, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    movsd   .Lc5, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    movsd   .Lneg1, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -104(%rbp)

    # Right face: compute numerator and denominator
    # w1_r = 0.1*c1, w2_r = 0.6*c2, w3_r = 0.3*c3
    # num_r = w1_r*d0 + w2_r*d1 + w3_r*d2
    # den_r = w1_r + w2_r + w3_r

    movsd   %xmm11, %xmm8
    movsd   .Lc01, %xmm9
    mulsd   %xmm9, %xmm8       # w1_r
    movsd   -88(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -112(%rbp)  # w1_r*d0

    movsd   %xmm12, %xmm8
    movsd   .Lc06, %xmm9
    mulsd   %xmm9, %xmm8       # w2_r
    movsd   -96(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -120(%rbp)  # w2_r*d1

    movsd   %xmm13, %xmm8
    movsd   .Lc03, %xmm9
    mulsd   %xmm9, %xmm8       # w3_r
    movsd   -104(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -128(%rbp)  # w3_r*d2

    # num_r
    movsd   -112(%rbp), %xmm8
    movsd   -120(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   -128(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -136(%rbp)

    # den_r
    movsd   %xmm11, %xmm8
    movsd   .Lc01, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm12, %xmm9
    movsd   .Lc06, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm13, %xmm9
    movsd   .Lc03, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -144(%rbp)

    # face_r_unmixed = num_r / den_r / 6
    movsd   -136(%rbp), %xmm8
    movsd   -144(%rbp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   .Lc6, %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -152(%rbp)

    # Left face: weights proportional to 0.3*c1, 0.6*c2, 0.1*c3
    # Candidates: (-s0+5*s1+2*s2)/6, (2*s1+5*s2-s3)/6, (11*s2-7*s3+2*s4)/6

    # e0 = -s0 + 5*s1 + 2*s2
    movsd   %xmm0, %xmm8
    movsd   .Lneg1, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm1, %xmm9
    movsd   .Lc5, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    movsd   .Lc2, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -160(%rbp)

    # e1 = 2*s1 + 5*s2 - s3
    movsd   %xmm1, %xmm8
    movsd   .Lc2, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    movsd   .Lc5, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    movsd   .Lneg1, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -168(%rbp)

    # e2 = 11*s2 - 7*s3 + 2*s4
    movsd   %xmm2, %xmm8
    movsd   .Lc11, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    movsd   .Lc7, %xmm10
    mulsd   %xmm10, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    movsd   .Lc2, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -176(%rbp)

    # Left face: compute numerator and denominator
    # w1_l = 0.3*c1, w2_l = 0.6*c2, w3_l = 0.1*c3
    # num_l = w1_l*e0 + w2_l*e1 + w3_l*e2
    # den_l = w1_l + w2_l + w3_l

    movsd   %xmm11, %xmm8
    movsd   .Lc03, %xmm9
    mulsd   %xmm9, %xmm8       # w1_l
    movsd   -160(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -184(%rbp)

    movsd   %xmm12, %xmm8
    movsd   .Lc06, %xmm9
    mulsd   %xmm9, %xmm8       # w2_l
    movsd   -168(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -192(%rbp)

    movsd   %xmm13, %xmm8
    movsd   .Lc01, %xmm9
    mulsd   %xmm9, %xmm8       # w3_l
    movsd   -176(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -200(%rbp)

    # num_l
    movsd   -184(%rbp), %xmm8
    movsd   -192(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   -200(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -208(%rbp)

    # den_l
    movsd   %xmm11, %xmm8
    movsd   .Lc03, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm12, %xmm9
    movsd   .Lc06, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm13, %xmm9
    movsd   .Lc01, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -216(%rbp)

    # face_l_unmixed = num_l / den_l / 6
    movsd   -208(%rbp), %xmm8
    movsd   -216(%rbp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   .Lc6, %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -224(%rbp)

    # Mix with flat[i]: face = flat[i] * face + (1-flat[i]) * s2
    # face_r_mixed
    movsd   -152(%rbp), %xmm8
    movsd   %xmm15, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   .Lc1, %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm8
    movsd   %xmm8, -232(%rbp)

    # face_l_mixed
    movsd   -224(%rbp), %xmm8
    movsd   %xmm15, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   .Lc1, %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm8
    movsd   %xmm8, -240(%rbp)

    # Check: if (face_r - s2) * (s2 - face_l) <= 0, set both to s2
    movsd   -232(%rbp), %xmm8
    subsd   %xmm2, %xmm8       # face_r - s2
    movsd   %xmm2, %xmm9
    movsd   -240(%rbp), %xmm10
    subsd   %xmm10, %xmm9      # s2 - face_l
    mulsd   %xmm9, %xmm8

    # Check if xmm8 <= 0
    movsd   .Lc0, %xmm9
    ucomisd %xmm9, %xmm8
    jbe     .L_set_both_s2

    # Otherwise, store face_l in qm and face_r in qp
    leaq    (%r15,%rax,8), %r10
    imulq   $7, %r10
    movsd   -240(%rbp), (%r10,%rdx)

    leaq    (%rbx,%rax,8), %r10
    imulq   $7, %r10
    movsd   -232(%rbp), (%r10,%rdx)

    incq    %rcx
    jmp     .L_v_loop

.L_set_both_s2:
    leaq    (%r15,%rax,8), %r10
    imulq   $7, %r10
    movsd   %xmm2, (%r10,%rdx)

    leaq    (%rbx,%rax,8), %r10
    imulq   $7, %r10
    movsd   %xmm2, (%r10,%rdx)

    incq    %rcx
    jmp     .L_v_loop

.L_next_cell:
    # Clamp density and pressure for both qm and qp
    # qm base
    leaq    (%r15,%rax,8), %r10
    imulq   $7, %r10

    # Clamp density (offset 0)
    movsd   (%r10), %xmm0
    movsd   -40(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    # Clamp pressure (offset 32)
    movsd   32(%r10), %xmm0
    movsd   -48(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    # qp base
    leaq    (%rbx,%rax,8), %r10
    imulq   $7, %r10

    # Clamp density
    movsd   (%r10), %xmm0
    movsd   -40(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    # Clamp pressure
    movsd   32(%r10), %xmm0
    movsd   -48(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    incq    %rax
    jmp     .L_i_loop

.L_done:
    addq    $512, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_weno, .-spark_weno
