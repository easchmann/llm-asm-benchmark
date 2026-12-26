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
    subq    $256, %rsp

    # Parameters (System V):
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %rcx = smalldens (x87 double, but on x86-64 Linux, doubles go in xmm0)
    # %r8  = smallpres (xmm1)
    # %r9  = qm
    # 8(%rbp) = qp

    # Actually on x86-64 System V:
    # int/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # floating point args: xmm0, xmm1, ...
    # The function signature is:
    # void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
    # So: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r9=qm, [rsp+8]=qp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # q
    movq    %rdx, %r14        # flat
    movq    %r9, %r15         # qm
    movq    8(%rbp), %rbx     # qp

    # Store smalldens and smallpres on stack
    movsd   %xmm0, -16(%rbp)  # smalldens
    movsd   %xmm1, -24(%rbp)  # smallpres

    xorl    %eax, %eax        # i = 0

.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_done

    # rax = i (0 to n-1)
    # Compute q base for cell i: q + 7*(i+2)*8 = q + 56*i + 112
    # Actually q[7*(i+2)+v], so base for cell i is q + (i+2)*56
    # But we need s0 to s4 which are cells i-2 to i+2
    # s0 = cell i-2: offset (i-2+2)*56 = i*56
    # s1 = cell i-1: offset (i-1+2)*56 = (i+1)*56
    # s2 = cell i:   offset (i+2)*56
    # s3 = cell i+1: offset (i+3)*56
    # s4 = cell i+2: offset (i+4)*56

    # Let me compute base pointers
    # q_base_i = q + 56*i
    # s0 offset = 0, s1 = 56, s2 = 112, s3 = 168, s4 = 224

    leaq    (%r13,%rax,8), %r10
    imulq   $7, %r10          # r10 = q + 56*i

    # qm base: qm + 56*i
    leaq    (%r15,%rax,8), %r11
    imulq   $7, %r11          # r11 = qm + 56*i

    # qp base: qp + 56*i
    leaq    (%rbx,%rax,8), %r10
    imulq   $7, %r10
    movq    %r10, -32(%rbp)   # save qp_base on stack

    # Load flat[i]
    movsd   (%r14,%rax,8), %xmm15

    # Store s2 on stack for later use (it's the cell value)
    # We'll process each variable v = 0..6

    xorl    %ecx, %ecx

.L_v_loop:
    cmpl    $7, %ecx
    jge     .L_next_cell

    # v = ecx
    movl    %ecx, %edx
    sall    %edx, 3           # edx = v*8

    # Reload q base
    leaq    (%r13,%rax,8), %r10
    imulq   $7, %r10          # r10 = q + 56*i

    # Load s0..s4 for variable v
    movsd   (%r10,%rdx), %xmm0        # s0
    movsd   56(%r10,%rdx), %xmm1      # s1
    movsd   112(%r10,%rdx), %xmm2     # s2
    movsd   168(%r10,%rdx), %xmm3     # s3
    movsd   224(%r10,%rdx), %xmm4     # s4

    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2

    # b1
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    movsd   $Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm2, %xmm5          # s0-2*s1+s2
    movsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   $Lc1312, %xmm8
    mulsd   %xmm8, %xmm7

    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    movsd   $Lc4, %xmm9
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm5
    movsd   %xmm2, %xmm6
    movsd   $Lc3, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm5          # s0-4*s1+3*s2
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   $Lc025, %xmm9
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm7          # b1
    movsd   %xmm7, -40(%rbp)

    # b2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    movsd   $Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm3, %xmm5          # s1-2*s2+s3
    movsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   $Lc1312, %xmm8
    mulsd   %xmm8, %xmm7

    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5          # s1-s3
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   $Lc025, %xmm9
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm7          # b2
    movsd   %xmm7, -48(%rbp)

    # b3
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    movsd   $Lc2, %xmm7
    mulsd   %xmm6, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5          # s2-2*s3+s4
    movsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   $Lc1312, %xmm8
    mulsd   %xmm8, %xmm7

    movsd   %xmm2, %xmm5
    movsd   $Lc3, %xmm6
    mulsd   %xmm6, %xmm5          # 3*s2
    movsd   %xmm3, %xmm6
    movsd   $Lc4, %xmm9
    mulsd   %xmm9, %xmm6          # 4*s3
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5          # 3*s2-4*s3+s4
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   $Lc025, %xmm9
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm7          # b3
    movsd   %xmm7, -56(%rbp)

    # Load b1, b2, b3
    movsd   -40(%rbp), %xmm5     # b1
    movsd   -48(%rbp), %xmm6     # b2
    movsd   -56(%rbp), %xmm7     # b3

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, %xmm9
    movsd   %xmm9, %xmm9
    # Clear sign bit
    andpd   $0xFFFFFFFF, %xmm9   # This won't work directly; let's use a different approach
    # Actually, let's use ucomisd
    ucomisd %xmm7, %xmm5
    jae     .L_tau_pos
    movsd   %xmm7, %xmm8
    subsd   %xmm5, %xmm8          # tau = b3 - b1
    jmp     .L_tau_done
.L_tau_pos:
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8          # tau = b1 - b3
.L_tau_done:
    # xmm8 = tau

    # c_k = 1 + tau / (b_k + 1e-36)
    # c1
    movsd   %xmm5, %xmm9
    movsd   $Lc1e36, %xmm11
    addsd   %xmm11, %xmm9
    movsd   %xmm8, %xmm11
    divsd   %xmm9, %xmm11
    movsd   $Lc1, %xmm9
    addsd   %xmm11, %xmm9         # c1
    movsd   %xmm9, %xmm10

    # c2
    movsd   %xmm6, %xmm9
    movsd   $Lc1e36, %xmm11
    addsd   %xmm11, %xmm9
    movsd   %xmm8, %xmm11
    divsd   %xmm9, %xmm11
    movsd   $Lc1, %xmm9
    addsd   %xmm11, %xmm9         # c2
    movsd   %xmm9, %xmm11

    # c3
    movsd   %xmm7, %xmm9
    movsd   $Lc1e36, %xmm11
    addsd   %xmm11, %xmm9
    movsd   %xmm8, %xmm11
    divsd   %xmm9, %xmm11
    movsd   $Lc1, %xmm9
    addsd   %xmm11, %xmm9         # c3
    movsd   %xmm9, %xmm13

    # Right face: weights proportional to 0.1*c1, 0.6*c2, 0.3*c3
    # Candidates: (2*s0-7*s1+11*s2)/6, (-s1+5*s2+2*s3)/6, (2*s2+5*s3-s4)/6
    # Compute without /6, then divide by 6 at the end

    # d0 = 2*s0 - 7*s1 + 11*s2
    movsd   %xmm0, %xmm8
    movsd   $Lc2, %xmm9
    mulsd   %xmm9, %xmm8          # 2*s0
    movsd   %xmm1, %xmm9
    movsd   $Lc7, %xmm11
    mulsd   %xmm11, %xmm9         # 7*s1
    subsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    movsd   $Lc11, %xmm11
    mulsd   %xmm11, %xmm9         # 11*s2
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -64(%rbp)      # store d0

    # d1 = -s1 + 5*s2 + 2*s3
    movsd   %xmm1, %xmm8
    xorpd   %xmm9, %xmm9
    subsd   %xmm8, %xmm9          # -s1
    movsd   %xmm2, %xmm8
    movsd   $Lc5, %xmm11
    mulsd   %xmm11, %xmm8
    addsd   %xmm8, %xmm9
    movsd   %xmm3, %xmm8
    movsd   $Lc2, %xmm11
    mulsd   %xmm11, %xmm8
    addsd   %xmm8, %xmm9
    movsd   %xmm9, -72(%rbp)      # store d1

    # d2 = 2*s2 + 5*s3 - s4
    movsd   %xmm2, %xmm8
    movsd   $Lc2, %xmm9
    mulsd   %xmm9, %xmm8          # 2*s2
    movsd   %xmm3, %xmm9
    movsd   $Lc5, %xmm11
    mulsd   %xmm11, %xmm9         # 5*s3
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    xorpd   %xmm9, %xmm9
    subsd   %xmm4, %xmm9          # -s4
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -80(%rbp)      # store d2

    # Right face numerator and denominator
    # w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3
    movsd   %xmm10, %xmm8
    movsd   $Lc01, %xmm9
    mulsd   %xmm9, %xmm8          # w1
    movsd   -64(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -88(%rbp)

    movsd   %xmm11, %xmm8
    movsd   $Lc06, %xmm9
    mulsd   %xmm9, %xmm8          # w2
    movsd   -72(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -96(%rbp)

    movsd   %xmm13, %xmm8
    movsd   $Lc03, %xmm9
    mulsd   %xmm9, %xmm8          # w3
    movsd   -80(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -104(%rbp)

    # numerator = sum
    movsd   -88(%rbp), %xmm8
    movsd   -96(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   -104(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -112(%rbp)     # store right numerator

    # denominator = w1 + w2 + w3
    movsd   %xmm10, %xmm8
    movsd   $Lc01, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm11, %xmm9
    movsd   $Lc06, %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm13, %xmm9
    movsd   $Lc03, %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -120(%rbp)     # store right denominator

    # face_r = numerator / denominator / 6
    movsd   -112(%rbp), %xmm8
    movsd   -120(%rbp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   $Lc6, %xmm9
    divsd   %xmm9, %xmm8          # face_r (unmixed)
    movsd   %xmm8, -128(%rbp)

    # Left face: weights proportional to 0.3*c1, 0.6*c2, 0.1*c3
    # Candidates: (-s0+5*s1+2*s2)/6, (2*s1+5*s2-s3)/6, (11*s2-7*s3+2*s4)/6

    # e0 = -s0 + 5*s1 + 2*s2
    movsd   %xmm0, %xmm8
    xorpd   %xmm9, %xmm9
    subsd   %xmm8, %xmm9          # -s0
    movsd   %xmm1, %xmm8
    movsd   $Lc5, %xmm11
    mulsd   %xmm11, %xmm8
    addsd   %xmm8, %xmm9
    movsd   %xmm2, %xmm8
    movsd   $Lc2, %xmm11
    mulsd   %xmm11, %xmm8
    addsd   %xmm8, %xmm9
    movsd   %xmm9, -136(%rbp)     # store e0

    # e1 = 2*s1 + 5*s2 - s3
    movsd   %xmm1, %xmm8
    movsd   $Lc2, %xmm9
    mulsd   %xmm9, %xmm8          # 2*s1
    movsd   %xmm2, %xmm9
    movsd   $Lc5, %xmm11
    mulsd   %xmm11, %xmm9         # 5*s2
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    xorpd   %xmm9, %xmm9
    subsd   %xmm3, %xmm9          # -s3
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -144(%rbp)     # store e1

    # e2 = 11*s2 - 7*s3 + 2*s4
    movsd   %xmm2, %xmm8
    movsd   $Lc11, %xmm9
    mulsd   %xmm9, %xmm8          # 11*s2
    movsd   %xmm3, %xmm9
    movsd   $Lc7, %xmm11
    mulsd   %xmm11, %xmm9         # 7*s3
    subsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    movsd   $Lc2, %xmm11
    mulsd   %xmm11, %xmm9         # 2*s4
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -152(%rbp)     # store e2

    # Left face numerator and denominator
    movsd   %xmm10, %xmm8
    movsd   $Lc03, %xmm9
    mulsd   %xmm9, %xmm8          # w1_l = 0.3*c1
    movsd   -136(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -160(%rbp)

    movsd   %xmm11, %xmm8
    movsd   $Lc06, %xmm9
    mulsd   %xmm9, %xmm8          # w2_l = 0.6*c2
    movsd   -144(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -168(%rbp)

    movsd   %xmm13, %xmm8
    movsd   $Lc01, %xmm9
    mulsd   %xmm9, %xmm8          # w3_l = 0.1*c3
    movsd   -152(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm9, -176(%rbp)

    # numerator_l
    movsd   -160(%rbp), %xmm8
    movsd   -168(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   -176(%rbp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -184(%rbp)

    # denominator_l
    movsd   %xmm10, %xmm8
    movsd   $Lc03, %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm11, %xmm9
    movsd   $Lc06, %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm13, %xmm9
    movsd   $Lc01, %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -192(%rbp)

    # face_l = numerator_l / denominator_l / 6
    movsd   -184(%rbp), %xmm8
    movsd   -192(%rbp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   $Lc6, %xmm9
    divsd   %xmm9, %xmm8          # face_l (unmixed)
    movsd   %xmm8, -200(%rbp)

    # Now mix both with flat[i]
    # face = flat[i] * face + (1-flat[i]) * s2
    movsd   -128(%rbp), %xmm8     # face_r unmixed
    movsd   %xmm15, %xmm9         # flat[i]
    mulsd   %xmm9, %xmm8
    movsd   $Lc1, %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm2, %xmm11         # s2
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm8         # face_r mixed
    movsd   %xmm8, -208(%rbp)

    movsd   -200(%rbp), %xmm8     # face_l unmixed
    movsd   %xmm15, %xmm9         # flat[i]
    mulsd   %xmm9, %xmm8
    movsd   $Lc1, %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm2, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm8         # face_l mixed
    movsd   %xmm8, -216(%rbp)

    # Check: if (face_r - s2) * (s2 - face_l) <= 0, both = s2
    movsd   -208(%rbp), %xmm8     # face_r
    subsd   %xmm2, %xmm8          # face_r - s2
    movsd   %xmm2, %xmm9
    movsd   -216(%rbp), %xmm11    # face_l
    subsd   %xmm11, %xmm9         # s2 - face_l
    mulsd   %xmm9, %xmm8
    ucomisd $Lc1, %xmm8
    # Actually we need to check if <= 0
    # If xmm8 <= 0, set both to s2
    js      .L_set_both_s2
    je      .L_set_both_s2

    # Otherwise, store face_l in qm and face_r in qp
    leaq    (%r11,%rdx), %r10
    movsd   -216(%rbp), (%r10)

    movq    -32(%rbp), %r10
    movsd   -208(%rbp), (%r10)

    incq    %rcx
    jmp     .L_v_loop

.L_set_both_s2:
    leaq    (%r11,%rdx), %r10
    movsd   %xmm2, (%r10)

    movq    -32(%rbp), %r10
    movsd   %xmm2, (%r10)

    incq    %rcx
    jmp     .L_v_loop

.L_next_cell:
    # Clamp density and pressure for both qm and qp
    leaq    (%r15,%rax,8), %r10
    imulq   $7, %r10              # r10 = qm + 56*i

    # Clamp density (offset 0)
    movsd   (%r10), %xmm0
    movsd   -16(%rbp), %xmm1      # smalldens
    minsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    # Clamp pressure (offset 32)
    movsd   32(%r10), %xmm0
    movsd   -24(%rbp), %xmm1      # smallpres
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    # qp
    movq    -32(%rbp), %r10

    # Clamp density
    movsd   (%r10), %xmm0
    movsd   -16(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    # Clamp pressure
    movsd   32(%r10), %xmm0
    movsd   -24(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    incq    %rax
    jmp     .L_i_loop

.L_done:
    addq    $256, %rsp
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
