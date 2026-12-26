# spark_weno: WeNO reconstruction
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# System V x86-64:
#   rdi = n
#   rsi = q
#   rdx = flat
#   rcx = smalldens
#   r8  = smallpres
#   r9  = qm
#   [rsp+8] = qp
#
# Uses SSE2 instructions.

    .text
    .globl spark_weno
    .type spark_weno, @function

# Constants
    .data
.one_over_36:       .double 1.0e-36
.thirteen_over_12:  .double 1.0833333333333333   # 13/12
.quarter:           .double 0.25
.d01:               .double 0.1
.d06:               .double 0.6
.d03:               .double 0.3
.one:               .double 1.0
.zero:              .double 0.0
.two:               .double 2.0
.three:             .double 3.0
.four:              .double 4.0
.six:               .double 6.0

    .text

spark_weno:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r11      # n
    movq    %rsi, %r12      # q
    movq    %rdx, %r13      # flat
    movsd   %rcx, %xmm14    # smalldens
    movsd   %r8,  %xmm15    # smallpres
    movq    %r9,  %r14      # qm
    movq    8(%rsp), %r15   # qp (after pushes, original rsp+8)

    # If n <= 0, return
    testq   %r11, %r11
    jle     .Ldone

    # Preload constants into XMM registers
    movsd   .one_over_36, %xmm6
    movsd   .thirteen_over_12, %xmm7
    movsd   .quarter, %xmm8
    movsd   .d01, %xmm9
    movsd   .d06, %xmm10
    movsd   .d03, %xmm11
    movsd   .one, %xmm12
    movsd   .zero, %xmm13
    movsd   .two, %xmm5
    movsd   .three, %xmm4
    movsd   .four, %xmm3
    movsd   .six, %xmm2

    # i = 0
    xorl    %eax, %eax      # i = 0

.Louter:
    # Check i < n
    cmpl    %r11d, %eax
    jge     .Ldone

    # eax = i
    # Compute 7*i
    movl    %eax, %ecx
    imull   $7, %ecx        # ecx = 7*i

    # r9 = q + 56*i (base for cell i-2, i.e., physical index i)
    leaq    (%r12, %rcx, 8), %r9

    # qm base: r14 + 56*i
    leaq    (%r14, %rcx, 8), %r10

    # qp base: r15 + 56*i
    leaq    (%r15, %rcx, 8), %r11

    # flat[i]: r13 + 8*i
    leaq    (%r13, %rax, 8), %r8

    # Process v = 0..6
    xorl    %r12d, %r12d    # v = 0

.Lvar_loop:
    # r12d = v
    # Load s0..s4 into xmm0-xmm4
    # s0 = q + 56*i + 8*v
    movsd   (%r9, %r12, 8), %xmm0
    # s1 = q + 56*i + 56 + 8*v
    movsd   56(%r9, %r12, 8), %xmm1
    # s2 = q + 56*i + 112 + 8*v
    movsd   112(%r9, %r12, 8), %xmm2
    # s3 = q + 56*i + 168 + 8*v
    movsd   168(%r9, %r12, 8), %xmm3
    # s4 = q + 56*i + 224 + 8*v
    movsd   224(%r9, %r12, 8), %xmm4

    # Save s0-s4 to stack for later use (we'll clobber xmm0-xmm4)
    movsd   %xmm0, -8(%rsp)     # save s0
    movsd   %xmm1, -16(%rsp)    # save s1
    movsd   %xmm2, -24(%rsp)    # save s2
    movsd   %xmm3, -32(%rsp)    # save s3
    movsd   %xmm4, -40(%rsp)    # save s4

    # t1a = s0 - 2*s1 + s2
    movsd   -8(%rsp), %xmm0     # s0
    movsd   -16(%rsp), %xmm1    # s1
    movsd   -24(%rsp), %xmm2    # s2
    movsd   -32(%rsp), %xmm3    # s3
    movsd   -40(%rsp), %xmm4    # s4

    # t1a = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5        # xmm5 = 2*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6        # xmm6 = s0 - 2*s1
    addsd   %xmm2, %xmm6        # xmm6 = t1a
    movsd   %xmm6, -48(%rsp)    # save t1a

    # t1b = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5        # xmm5 = 2*s1
    addsd   %xmm5, %xmm5        # xmm5 = 4*s1
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7        # xmm7 = 2*s2
    addsd   %xmm2, %xmm7        # xmm7 = 3*s2
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6        # xmm6 = s0 - 4*s1
    addsd   %xmm7, %xmm6        # xmm6 = t1b
    movsd   %xmm6, -56(%rsp)    # save t1b

    # t2a = s1 - 2*s2 + s3
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5        # xmm5 = 2*s2
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6        # xmm6 = s1 - 2*s2
    addsd   %xmm3, %xmm6        # xmm6 = t2a
    movsd   %xmm6, -64(%rsp)    # save t2a

    # t2b = s1 - s3
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6        # xmm6 = t2b
    movsd   %xmm6, -72(%rsp)    # save t2b

    # t3a = s2 - 2*s3 + s4
    movsd   %xmm3, %xmm5
    addsd   %xmm3, %xmm5        # xmm5 = 2*s3
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6        # xmm6 = s2 - 2*s3
    addsd   %xmm4, %xmm6        # xmm6 = t3a
    movsd   %xmm6, -80(%rsp)    # save t3a

    # t3b = 3*s2 - 4*s3 + s4
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5        # xmm5 = 2*s2
    addsd   %xmm2, %xmm5        # xmm5 = 3*s2
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7        # xmm7 = 2*s3
    addsd   %xmm7, %xmm7        # xmm7 = 4*s3
    movsd   %xmm5, %xmm6
    subsd   %xmm7, %xmm6        # xmm6 = 3*s2 - 4*s3
    addsd   %xmm4, %xmm6        # xmm6 = t3b
    movsd   %xmm6, -88(%rsp)    # save t3b

    # b1 = (13/12)*t1a^2 + (1/4)*t1b^2
    movsd   -48(%rsp), %xmm0    # t1a
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0        # xmm0 = t1a^2
    mulsd   .thirteen_over_12, %xmm0  # xmm0 = (13/12)*t1a^2
    movsd   -56(%rsp), %xmm1    # t1b
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1        # xmm1 = t1b^2
    mulsd   .quarter, %xmm1     # xmm1 = (1/4)*t1b^2
    addsd   %xmm1, %xmm0        # xmm0 = b1
    movsd   %xmm0, -96(%rsp)    # save b1

    # b2 = (13/12)*t2a^2 + (1/4)*t2b^2
    movsd   -64(%rsp), %xmm0    # t2a
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0        # xmm0 = t2a^2
    mulsd   .thirteen_over_12, %xmm0  # xmm0 = (13/12)*t2a^2
    movsd   -72(%rsp), %xmm1    # t2b
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1        # xmm1 = t2b^2
    mulsd   .quarter, %xmm1     # xmm1 = (1/4)*t2b^2
    addsd   %xmm1, %xmm0        # xmm0 = b2
    movsd   %xmm0, -104(%rsp)   # save b2

    # b3 = (13/12)*t3a^2 + (1/4)*t3b^2
    movsd   -80(%rsp), %xmm0    # t3a
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0        # xmm0 = t3a^2
    mulsd   .thirteen_over_12, %xmm0  # xmm0 = (13/12)*t3a^2
    movsd   -88(%rsp), %xmm1    # t3b
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1        # xmm1 = t3b^2
    mulsd   .quarter, %xmm1     # xmm1 = (1/4)*t3b^2
    addsd   %xmm1, %xmm0        # xmm0 = b3
    movsd   %xmm0, -112(%rsp)   # save b3

    # Now compute ck for k=1,2,3: ck = 1 + |b1-bk|/(bk+1e-36)
    # c1 = 1 + |b1-b1|/(b1+1e-36) = 1
    # c2 = 1 + |b1-b2|/(b2+1e-36)
    # c3 = 1 + |b1-b3|/(b3+1e-36)

    # c1 = 1.0
    movsd   .one, %xmm5         # c1
    movsd   %xmm5, -120(%rsp)   # save c1

    # c2 = 1 + |b1-b2|/(b2+1e-36)
    movsd   -96(%rsp), %xmm0    # b1
    movsd   -104(%rsp), %xmm1   # b2
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2        # xmm2 = b1-b2
    # Compute |b1-b2|
    # Store to memory, clear sign bit, reload
    movsd   %xmm2, -128(%rsp)
    movq    -128(%rsp), %rax
    andq    $0x7fffffffffffffff, %rax
    movq    %rax, -128(%rsp)
    movsd   -128(%rsp), %xmm2   # xmm2 = |b1-b2|
    # denom = b2 + 1e-36
    movsd   -104(%rsp), %xmm0   # b2
    addsd   .one_over_36, %xmm0 # xmm0 = b2 + 1e-36
    # c2 = 1 + |b1-b2|/(b2+1e-36)
    divsd   %xmm0, %xmm2        # xmm2 = |b1-b2|/(b2+1e-36)
    addsd   .one, %xmm2         # xmm2 = c2
    movsd   %xmm2, -136(%rsp)   # save c2

    # c3 = 1 + |b1-b3|/(b3+1e-36)
    movsd   -96(%rsp), %xmm0    # b1
    movsd   -112(%rsp), %xmm1   # b3
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2        # xmm2 = b1-b3
    # Compute |b1-b3|
    movsd   %xmm2, -144(%rsp)
    movq    -144(%rsp), %rax
    andq    $0x7fffffffffffffff, %rax
    movq    %rax, -144(%rsp)
    movsd   -144(%rsp), %xmm2   # xmm2 = |b1-b3|
    # denom = b3 + 1e-36
    movsd   -112(%rsp), %xmm0   # b3
    addsd   .one_over_36, %xmm0 # xmm0 = b3 + 1e-36
    # c3 = 1 + |b1-b3|/(b3+1e-36)
    divsd   %xmm0, %xmm2        # xmm2 = |b1-b3|/(b3+1e-36)
    addsd   .one, %xmm2         # xmm2 = c3
    movsd   %xmm2, -152(%rsp)   # save c3

    # Now compute right face:
    # (d1, d2, d3) = (0.1, 0.6, 0.3)
    # a1 = 0.1 * c1 = 0.1 * 1 = 0.1
    # a2 = 0.6 * c2
    # a3 = 0.3 * c3
    # a1+a2+a3
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6

    movsd   -8(%rsp), %xmm0      # s0
    movsd   -16(%rsp), %xmm1     # s1
    movsd   -24(%rsp), %xmm2     # s2
    movsd   -32(%rsp), %xmm3     # s3
    movsd   -40(%rsp), %xmm4     # s4

    # a1 = 0.1 * c1 = 0.1
    movsd   .d01, %xmm5          # a1 = 0.1
    movsd   %xmm5, -160(%rsp)    # save a1

    # a2 = 0.6 * c2
    movsd   -136(%rsp), %xmm6    # c2
    mulsd   .d06, %xmm6          # a2
    movsd   %xmm6, -168(%rsp)    # save a2

    # a3 = 0.3 * c3
    movsd   -152(%rsp), %xmm7    # c3
    mulsd   .d03, %xmm7          # a3
    movsd   %xmm7, -176(%rsp)    # save a3

    # sum = a1+a2+a3
    addsd   %xmm6, %xmm5         # xmm5 = a1+a2
    addsd   %xmm7, %xmm5         # xmm5 = a1+a2+a3
    movsd   %xmm5, -184(%rsp)    # save sum

    # w1 = a1/sum
    movsd   -160(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w1
    movsd   %xmm8, -192(%rsp)    # save w1

    # w2 = a2/sum
    movsd   -168(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w2
    movsd   %xmm8, -200(%rsp)    # save w2

    # w3 = a3/sum
    movsd   -176(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w3
    movsd   %xmm8, -208(%rsp)    # save w3

    # Right face polynomial terms:
    # p1 = (2*s0-7*s1+11*s2)/6
    # p2 = (-s1+5*s2+2*s3)/6
    # p3 = (2*s2+5*s3-s4)/6

    # p1 = (2*s0-7*s1+11*s2)/6
    # 2*s0
    movsd   %xmm0, %xmm6
    addsd   %xmm0, %xmm6         # xmm6 = 2*s0
    # 7*s1
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s1
    addsd   %xmm7, %xmm7         # xmm7 = 4*s1
    addsd   %xmm7, %xmm7         # xmm7 = 6*s1
    addsd   %xmm1, %xmm7         # xmm7 = 7*s1
    # 2*s0 - 7*s1
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8         # xmm8 = 2*s0 - 7*s1
    # 11*s2
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s2
    addsd   %xmm7, %xmm7         # xmm7 = 4*s2
    addsd   %xmm7, %xmm7         # xmm7 = 8*s2
    addsd   %xmm2, %xmm7         # xmm7 = 9*s2
    addsd   %xmm2, %xmm7         # xmm7 = 10*s2
    addsd   %xmm2, %xmm7         # xmm7 = 11*s2
    # 2*s0 - 7*s1 + 11*s2
    addsd   %xmm7, %xmm8         # xmm8 = 2*s0 - 7*s1 + 11*s2
    # Divide by 6
    divsd   .six, %xmm8          # p1
    movsd   %xmm8, -216(%rsp)    # save p1

    # p2 = (-s1+5*s2+2*s3)/6
    # -s1
    movsd   %xmm1, %xmm6
    subsd   %xmm6, .zero, %xmm6  # xmm6 = -s1 (using 0 - s1)
    # 5*s2
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s2
    addsd   %xmm7, %xmm7         # xmm7 = 4*s2
    addsd   %xmm2, %xmm7         # xmm7 = 5*s2
    # -s1 + 5*s2
    addsd   %xmm7, %xmm6         # xmm6 = -s1 + 5*s2
    # 2*s3
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s3
    # -s1 + 5*s2 + 2*s3
    addsd   %xmm7, %xmm6         # xmm6 = -s1 + 5*s2 + 2*s3
    # Divide by 6
    divsd   .six, %xmm6          # p2
    movsd   %xmm6, -224(%rsp)    # save p2

    # p3 = (2*s2+5*s3-s4)/6
    # 2*s2
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6         # xmm6 = 2*s2
    # 5*s3
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s3
    addsd   %xmm7, %xmm7         # xmm7 = 4*s3
    addsd   %xmm3, %xmm7         # xmm7 = 5*s3
    # 2*s2 + 5*s3
    addsd   %xmm7, %xmm6         # xmm6 = 2*s2 + 5*s3
    # -s4
    movsd   %xmm4, %xmm7
    subsd   %xmm7, .zero, %xmm7  # xmm7 = -s4
    # 2*s2 + 5*s3 - s4
    addsd   %xmm7, %xmm6         # xmm6 = 2*s2 + 5*s3 - s4
    # Divide by 6
    divsd   .six, %xmm6          # p3
    movsd   %xmm6, -232(%rsp)    # save p3

    # r = w1*p1 + w2*p2 + w3*p3
    # w1*p1
    movsd   -192(%rsp), %xmm5
    movsd   -216(%rsp), %xmm6
    mulsd   %xmm6, %xmm5         # xmm5 = w1*p1
    # w2*p2
    movsd   -200(%rsp), %xmm7
    movsd   -224(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = w2*p2
    # w1*p1 + w2*p2
    addsd   %xmm7, %xmm5         # xmm5 = w1*p1 + w2*p2
    # w3*p3
    movsd   -208(%rsp), %xmm7
    movsd   -232(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = w3*p3
    # r = w1*p1 + w2*p2 + w3*p3
    addsd   %xmm7, %xmm5         # xmm5 = r (before blending)
    movsd   %xmm5, -240(%rsp)    # save r

    # Blend: r = f*r + (1-f)*s2
    movsd   (%r8), %xmm6         # f
    movsd   -240(%rsp), %xmm7
    mulsd   %xmm7, %xmm6         # xmm6 = f*r
    # 1-f
    movsd   .one, %xmm7
    movsd   (%r8), %xmm8
    subsd   %xmm8, %xmm7         # xmm7 = 1-f
    # (1-f)*s2
    movsd   -24(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = (1-f)*s2
    # r = f*r + (1-f)*s2
    addsd   %xmm7, %xmm6         # xmm6 = r
    movsd   %xmm6, -248(%rsp)    # save blended r

    # Left face:
    # (d1, d2, d3) = (0.3, 0.6, 0.1)
    # a1 = 0.3 * c1 = 0.3
    # a2 = 0.6 * c2
    # a3 = 0.1 * c3

    movsd   .d03, %xmm5          # a1 = 0.3
    movsd   %xmm5, -256(%rsp)    # save a1

    # a2 = 0.6 * c2
    movsd   -136(%rsp), %xmm6    # c2
    mulsd   .d06, %xmm6          # a2
    movsd   %xmm6, -264(%rsp)    # save a2

    # a3 = 0.1 * c3
    movsd   -152(%rsp), %xmm7    # c3
    mulsd   .d01, %xmm7          # a3
    movsd   %xmm7, -272(%rsp)    # save a3

    # sum = a1+a2+a3
    addsd   %xmm6, %xmm5         # xmm5 = a1+a2
    addsd   %xmm7, %xmm5         # xmm5 = a1+a2+a3
    movsd   %xmm5, -280(%rsp)    # save sum

    # w1 = a1/sum
    movsd   -256(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w1
    movsd   %xmm8, -288(%rsp)    # save w1

    # w2 = a2/sum
    movsd   -264(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w2
    movsd   %xmm8, -296(%rsp)    # save w2

    # w3 = a3/sum
    movsd   -272(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8         # w3
    movsd   %xmm8, -304(%rsp)    # save w3

    # Left face polynomial terms:
    # p1 = (-s0+5*s1+2*s2)/6
    # p2 = (2*s1+5*s2-s3)/6
    # p3 = (11*s2-7*s3+2*s4)/6

    # p1 = (-s0+5*s1+2*s2)/6
    # -s0
    movsd   %xmm0, %xmm6
    subsd   %xmm6, .zero, %xmm6  # xmm6 = -s0
    # 5*s1
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s1
    addsd   %xmm7, %xmm7         # xmm7 = 4*s1
    addsd   %xmm1, %xmm7         # xmm7 = 5*s1
    # -s0 + 5*s1
    addsd   %xmm7, %xmm6         # xmm6 = -s0 + 5*s1
    # 2*s2
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s2
    # -s0 + 5*s1 + 2*s2
    addsd   %xmm7, %xmm6         # xmm6 = -s0 + 5*s1 + 2*s2
    # Divide by 6
    divsd   .six, %xmm6          # p1
    movsd   %xmm6, -312(%rsp)    # save p1

    # p2 = (2*s1+5*s2-s3)/6
    # 2*s1
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6         # xmm6 = 2*s1
    # 5*s2
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s2
    addsd   %xmm7, %xmm7         # xmm7 = 4*s2
    addsd   %xmm2, %xmm7         # xmm7 = 5*s2
    # 2*s1 + 5*s2
    addsd   %xmm7, %xmm6         # xmm6 = 2*s1 + 5*s2
    # -s3
    movsd   %xmm3, %xmm7
    subsd   %xmm7, .zero, %xmm7  # xmm7 = -s3
    # 2*s1 + 5*s2 - s3
    addsd   %xmm7, %xmm6         # xmm6 = 2*s1 + 5*s2 - s3
    # Divide by 6
    divsd   .six, %xmm6          # p2
    movsd   %xmm6, -320(%rsp)    # save p2

    # p3 = (11*s2-7*s3+2*s4)/6
    # 11*s2
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6         # xmm6 = 2*s2
    addsd   %xmm6, %xmm6         # xmm6 = 4*s2
    addsd   %xmm6, %xmm6         # xmm6 = 8*s2
    addsd   %xmm2, %xmm6         # xmm6 = 9*s2
    addsd   %xmm2, %xmm6         # xmm6 = 10*s2
    addsd   %xmm2, %xmm6         # xmm6 = 11*s2
    # 7*s3
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s3
    addsd   %xmm7, %xmm7         # xmm7 = 4*s3
    addsd   %xmm7, %xmm7         # xmm7 = 6*s3
    addsd   %xmm3, %xmm7         # xmm7 = 7*s3
    # 11*s2 - 7*s3
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8         # xmm8 = 11*s2 - 7*s3
    # 2*s4
    movsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm7         # xmm7 = 2*s4
    # 11*s2 - 7*s3 + 2*s4
    addsd   %xmm7, %xmm8         # xmm8 = 11*s2 - 7*s3 + 2*s4
    # Divide by 6
    divsd   .six, %xmm8          # p3
    movsd   %xmm8, -328(%rsp)    # save p3

    # l = w1*p1 + w2*p2 + w3*p3
    # w1*p1
    movsd   -288(%rsp), %xmm5
    movsd   -312(%rsp), %xmm6
    mulsd   %xmm6, %xmm5         # xmm5 = w1*p1
    # w2*p2
    movsd   -296(%rsp), %xmm7
    movsd   -320(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = w2*p2
    # w1*p1 + w2*p2
    addsd   %xmm7, %xmm5         # xmm5 = w1*p1 + w2*p2
    # w3*p3
    movsd   -304(%rsp), %xmm7
    movsd   -328(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = w3*p3
    # l = w1*p1 + w2*p2 + w3*p3
    addsd   %xmm7, %xmm5         # xmm5 = l (before blending)
    movsd   %xmm5, -336(%rsp)    # save l

    # Blend: l = f*l + (1-f)*s2
    movsd   (%r8), %xmm6         # f
    movsd   -336(%rsp), %xmm7
    mulsd   %xmm7, %xmm6         # xmm6 = f*l
    # 1-f
    movsd   .one, %xmm7
    movsd   (%r8), %xmm8
    subsd   %xmm8, %xmm7         # xmm7 = 1-f
    # (1-f)*s2
    movsd   -24(%rsp), %xmm8
    mulsd   %xmm8, %xmm7         # xmm7 = (1-f)*s2
    # l = f*l + (1-f)*s2
    addsd   %xmm7, %xmm6         # xmm6 = l
    movsd   %xmm6, -344(%rsp)    # save blended l

    # Monotonicity check:
    # if (r - s2) * (s2 - l) <= 0:
    #   r <- s2; l <- s2
    # r - s2
    movsd   -248(%rsp), %xmm0    # r
    movsd   -24(%rsp), %xmm1     # s2
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2         # xmm2 = r - s2
    # s2 - l
    movsd   -24(%rsp), %xmm0     # s2
    movsd   -344(%rsp), %xmm1    # l
    movsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3         # xmm3 = s2 - l
    # (r - s2) * (s2 - l)
    mulsd   %xmm3, %xmm2         # xmm2 = (r-s2)*(s2-l)
    # Check if <= 0
    comisd  %xmm2, %xmm0         # compare 0 with (r-s2)*(s2-l)
    jbe     .Lno_change          # if (r-s2)*(s2-l) <= 0, keep r and l as is
    # Otherwise, set r = s2 and l = s2
    movsd   -24(%rsp), %xmm2     # s2
    movsd   %xmm2, -248(%rsp)    # r = s2
    movsd   %xmm2, -344(%rsp)    # l = s2
    # Fall through (no jump)
    jmp     .Lstore

.Lno_change:
    # Keep r and l as computed

.Lstore:
    # Store r to qp[7*i+v]
    movsd   -248(%rsp), %xmm0
    movsd   %xmm0, (%r11, %r12, 8)   # qp[7*i+v]

    # Store l to qm[7*i+v]
    movsd   -344(%rsp), %xmm0
    movsd   %xmm0, (%r10, %r12, 8)   # qm[7*i+v]

    # Increment v
    addl    $1, %r12d
    cmpl    $6, %r12d
    jle     .Lvar_loop

    # After all 7 variables, apply max for density and pressure
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)

    movsd   (%r10), %xmm0       # qm[7*i+0]
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r10)

    movsd   32(%r10), %xmm0     # qm[7*i+4]
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r10)

    movsd   (%r11), %xmm0       # qp[7*i+0]
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r11)

    movsd   32(%r11), %xmm0     # qp[7*i+4]
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r11)

    # Next cell
    addl    $1, %eax
    jmp     .Louter

.Ldone:
    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_weno, .-spark_weno
