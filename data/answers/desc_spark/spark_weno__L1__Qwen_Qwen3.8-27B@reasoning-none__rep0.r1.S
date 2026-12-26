    .globl spark_weno
    .text
    .p2align 4

    .set D_13_12, 0x4026C69E3D4A43E0
    .set D_0_25,  0x3FC0000000000000
    .set D_1_0,   0x3FF0000000000000
    .set D_0_1,   0x3FBC000000000000
    .set D_0_6,   0x3FE3333333333333
    .set D_0_3,   0x3FD3333333333333
    .set D_EPS,   0x038750D34A3C6C44
    .set D_2_0,   0x4000000000000000
    .set D_3_0,   0x4008000000000000
    .set D_4_0,   0x4010000000000000
    .set D_5_0,   0x4014000000000000
    .set D_6_0,   0x4018000000000000
    .set D_7_0,   0x401C000000000000
    .set D_11_0,  0x4026000000000000
    .set D_1_6,   0x3FB5555555555555

    .type spark_weno, @function
    .globl spark_weno

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $192, %rsp

    movq %rdi, %r15
    movq %rsi, %rbx
    movq %rdx, %r12
    movq %rcx, %r13
    movq %r8, %r14
    movsd %xmm0, -176(%rbp)
    movsd %xmm1, -168(%rbp)

    cmpq $0, %r15
    jle .Ldone
    xorq %rax, %rax

.Lcell_loop:
    # rax = i (cell index)
    # Load f = flat[i]
    movq %rax, %rcx
    movsd (%r12,%rcx,8), %xmm0
    movsd %xmm0, -160(%rbp)

    # Load s0, s1, s2, s3, s4 for all 7 variables
    # q[i] = q + (i+2)*7
    movq %rax, %rcx
    leaq 2(%rcx), %rcx
    movq %rbx, %r8
    movq %rcx, %r9
    imulq $7, %r9
    addq %r8, %r9
    # r9 now points to q[i-2] start
    # Load s0 (cells i-2)
    movsd (%r9), %xmm1
    movsd 8(%r9), %xmm2
    movsd 16(%r9), %xmm3
    movsd 24(%r9), %xmm4
    movsd 32(%r9), %xmm5
    movsd 40(%r9), %xmm6
    movsd 48(%r9), %xmm7

    # s1 (cells i-1)
    movsd 56(%r9), %xmm0
    movsd 64(%r9), %xmm8
    movsd 72(%r9), %xmm9
    movsd 80(%r9), %xmm10
    movsd 88(%r9), %xmm11
    movsd 96(%r9), %xmm12
    movsd 104(%r9), %xmm13

    # s2 (cells i)
    movsd 112(%r9), %xmm0
    movsd 120(%r9), %xmm1
    movsd 128(%r9), %xmm2
    movsd 136(%r9), %xmm3
    movsd 144(%r9), %xmm4
    movsd 152(%r9), %xmm5
    movsd 160(%r9), %xmm6

    # s3 (cells i+1)
    movsd 168(%r9), %xmm7
    movsd 176(%r9), %xmm8
    movsd 184(%r9), %xmm9
    movsd 192(%r9), %xmm10
    movsd 200(%r9), %xmm11
    movsd 208(%r9), %xmm12
    movsd 216(%r9), %xmm13

    # s4 (cells i+2)
    movsd 224(%r9), %xmm0
    movsd 232(%r9), %xmm1
    movsd 240(%r9), %xmm2
    movsd 248(%r9), %xmm3
    movsd 256(%r9), %xmm4
    movsd 264(%r9), %xmm5
    movsd 272(%r9), %xmm6

    # Now compute for each variable v = 0..6
    # v=0: density
    # s0, s1, s2, s3, s4 in xmm registers from the loads above
    # Let's restructure: for each variable, we need s0..s4
    # I'll do each variable one at a time

    # v=0
    # s0 = cell i-2, var 0
    movq %rax, %rcx
    leaq 2(%rcx), %rcx
    movq %rbx, %r8
    movq %rcx, %r9
    imulq $7, %r9
    addq %r8, %r9
    # s0 = q[(i-2)*7+0]
    movsd (%r9), %xmm0
    # s1 = q[(i-1)*7+0] = q[i*7 + 0]
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rcx), %xmm1
    # s2 = q[(i+0)*7+0] + 7 = q[(i+1)*7+0]... wait
    # Cell i-2 is at offset (i-2+2)*7 = i*7
    # Cell i-1 is at offset (i-1+2)*7 = (i+1)*7
    # Cell i is at offset (i+2)*7
    # Cell i+1 is at offset (i+3)*7
    # Cell i+2 is at offset (i+4)*7

    # Let me redo the offsets properly
    # q[i] for cell index c (0 to n-1) is at q[7*(c+2)+v]
    # For cell i-2: c=i-2, offset = 7*(i-2+2) = 7*i
    # For cell i-1: c=i-1, offset = 7*(i-1+2) = 7*(i+1)
    # For cell i: c=i, offset = 7*(i+2)
    # For cell i+1: c=i+1, offset = 7*(i+3)
    # For cell i+2: c=i+2, offset = 7*(i+4)

    # I'll process each variable v = 0..6 separately
    # For each v, load s0..s4, compute r and l, store to qm and qp

    # v=0
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rcx), %xmm0          # s0
    movsd 7(%rcx), %xmm1         # s1
    movsd 14(%rcx), %xmm2        # s2
    movsd 21(%rcx), %xmm3        # s3
    movsd 28(%rcx), %xmm4        # s4

    # b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    # tau = |b1 - b3|
    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    # c1 = 1 + tau/(b1 + eps)
    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    # c2 = 1 + tau/(b2 + eps)
    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    # c3 = 1 + tau/(b3 + eps)
    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    # Right face: a_k = d_k * c_k, w_k = a_k / sum(a)
    # d = (0.1, 0.6, 0.3)
    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    # r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    # Compute each term
    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    # Left face: d = (0.3, 0.6, 0.1)
    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    # l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    # r = f*r + (1-f)*s2
    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    # l = f*l + (1-f)*s2
    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    # Check monotonicity: if (r - s2)*(s2 - l) <= 0, set r=l=s2
    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v0
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v0:
    # Store to qm and qp
    movq %rax, %rcx
    imulq $7, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # v=1
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $1, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v1
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v1:
    movq %rax, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # v=2
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $2, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v2
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v2:
    movq %rax, %rcx
    imulq $7, %rcx
    addq $2, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # v=3
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $3, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v3
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v3:
    movq %rax, %rcx
    imulq $7, %rcx
    addq $3, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # v=4: pressure
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $4, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v4
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v4:
    # Apply smallpres to pressure (v=4)
    movq %rax, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd -112(%rbp), %xmm5
    movsd (%r13,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rcx)
    movsd -112(%rbp), %xmm5
    movsd (%r14,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rcx)

    # v=5: gamma
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $5, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v5
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v5:
    movq %rax, %rcx
    imulq $7, %rcx
    addq $5, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # v=6: internal energy
    movq %rax, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    addq $6, %rcx
    movsd (%rcx), %xmm0
    movsd 7(%rcx), %xmm1
    movsd 14(%rcx), %xmm2
    movsd 21(%rcx), %xmm3
    movsd 28(%rcx), %xmm4

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd $D_4_0, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm7
    movsd $D_3_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd $D_13_12, %xmm7
    mulsd %xmm5, %xmm7
    movsd $D_0_25, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $D_2_0, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    movsd $D_3_0, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    movsd $D_4_0, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd $D_13_12, %xmm8
    mulsd %xmm5, %xmm8
    movsd $D_0_25, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm8
    movsd %xmm8, -136(%rbp)

    movsd -152(%rbp), %xmm5
    movsd -136(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movd $0x7FFFFFFFFFFFFFFF, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -128(%rbp)

    movsd -152(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    movsd -144(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp)

    movsd -136(%rbp), %xmm5
    movsd $D_EPS, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $D_1_0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_3, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -96(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -88(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -80(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -96(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)

    movsd %xmm0, %xmm5
    movsd $D_2_0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    movsd $D_7_0, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm5
    movsd $D_11_0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd $D_1_6, %xmm5
    mulsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm1, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm3, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -80(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6

    movsd %xmm2, %xmm5
    movsd $D_2_0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    movsd $D_5_0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm7
    movsd $D_1_6, %xmm5
    mulsd %xmm7, %xmm5
    movsd -72(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm7
    movsd $D_0_6, %xmm8
    mulsd %xmm7, %xmm8
    movsd -104(%rbp), %xmm9
    movsd $D_0_1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm8, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, -56(%rbp)

    movsd -120(%rbp), %xmm5
    movsd $D_0_3, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)

    movsd -112(%rbp), %xmm5
    movsd $D_0_6, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)

    movsd -104(%rbp), %xmm5
    movsd $D_0_1, %xmm6
    mulsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)

    movsd %xmm0, %xmm5
    negsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    movsd $D_5_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm2, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd $D_1_6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -48(%rbp), %xmm5
    mulsd %xmm7, %xmm5

    movsd %xmm1, %xmm7
    movsd $D_2_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm7
    movsd $D_5_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5

    movsd %xmm2, %xmm7
    movsd $D_11_0, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm3, %xmm7
    movsd $D_7_0, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm7
    movsd $D_2_0, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd $D_1_6, %xmm7
    mulsd %xmm8, %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, -24(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -16(%rbp)

    movsd -160(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd $D_1_0, %xmm7
    movsd -160(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -8(%rbp)

    movsd -16(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm5, %xmm7
    cmpsd $D_0_0, %xmm7
    jg .Lskip_v6
    movsd %xmm2, -16(%rbp)
    movsd %xmm2, -8(%rbp)
.Lskip_v6:
    movq %rax, %rcx
    imulq $7, %rcx
    addq $6, %rcx
    movsd -8(%rbp), %xmm5
    movsd %xmm5, (%r13,%rcx)
    movsd -16(%rbp), %xmm5
    movsd %xmm5, (%r14,%rcx)

    # Apply smalldens to density (v=0) for this cell
    movq %rax, %rcx
    imulq $7, %rcx
    movsd -176(%rbp), %xmm5
    movsd (%r13,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rcx)
    movsd -176(%rbp), %xmm5
    movsd (%r14,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rcx)

    incq %rax
    cmpq %r15, %rax
    jl .Lcell_loop

.Ldone:
    addq $192, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spark_weno, .-spark_weno
