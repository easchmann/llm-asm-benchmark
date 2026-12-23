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

    .data
.one_over_36:       .double 1.0e-36
.thirteen_over_12:  .double 1.0833333333333333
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
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11
    movq    %rsi, %r12
    movq    %rdx, %r13
    movsd   %rcx, %xmm14
    movsd   %r8,  %xmm15
    movq    %r9,  %r14
    movq    16(%rsp), %r15

    testq   %r11, %r11
    jle     .Ldone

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

    xorl    %eax, %eax

.Louter:
    cmpl    %r11d, %eax
    jge     .Ldone

    movl    %eax, %ecx
    imull   $7, %ecx

    leaq    (%r12, %rcx, 8), %r9
    leaq    (%r14, %rcx, 8), %r10
    leaq    (%r15, %rcx, 8), %r11
    leaq    (%r13, %rax, 8), %r8

    xorl    %r12d, %r12d

.Lvar_loop:
    movsd   (%r9, %r12, 8), %xmm0
    movsd   56(%r9, %r12, 8), %xmm1
    movsd   112(%r9, %r12, 8), %xmm2
    movsd   168(%r9, %r12, 8), %xmm3
    movsd   224(%r9, %r12, 8), %xmm4

    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    movsd   %xmm2, -24(%rsp)
    movsd   %xmm3, -32(%rsp)
    movsd   %xmm4, -40(%rsp)

    movsd   -8(%rsp), %xmm0
    movsd   -16(%rsp), %xmm1
    movsd   -24(%rsp), %xmm2
    movsd   -32(%rsp), %xmm3
    movsd   -40(%rsp), %xmm4

    # t1a = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, -48(%rsp)

    # t1b = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -56(%rsp)

    # t2a = s1 - 2*s2 + s3
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    movsd   %xmm6, -64(%rsp)

    # t2b = s1 - s3
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    movsd   %xmm6, -72(%rsp)

    # t3a = s2 - 2*s3 + s4
    movsd   %xmm3, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -80(%rsp)

    # t3b = 3*s2 - 4*s3 + s4
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    movsd   %xmm5, %xmm6
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -88(%rsp)

    # b1 = (13/12)*t1a^2 + (1/4)*t1b^2
    movsd   -48(%rsp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   .thirteen_over_12, %xmm0
    movsd   -56(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   .quarter, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -96(%rsp)

    # b2 = (13/12)*t2a^2 + (1/4)*t2b^2
    movsd   -64(%rsp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   .thirteen_over_12, %xmm0
    movsd   -72(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   .quarter, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -104(%rsp)

    # b3 = (13/12)*t3a^2 + (1/4)*t3b^2
    movsd   -80(%rsp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   .thirteen_over_12, %xmm0
    movsd   -88(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   .quarter, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -112(%rsp)

    # c1 = 1.0
    movsd   .one, %xmm5
    movsd   %xmm5, -120(%rsp)

    # c2 = 1 + |b1-b2|/(b2+1e-36)
    movsd   -96(%rsp), %xmm0
    movsd   -104(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, -128(%rsp)
    movq    -128(%rsp), %rax
    andq    $0x7fffffffffffffff, %rax
    movq    %rax, -128(%rsp)
    movsd   -128(%rsp), %xmm2
    movsd   -104(%rsp), %xmm0
    addsd   .one_over_36, %xmm0
    divsd   %xmm0, %xmm2
    addsd   .one, %xmm2
    movsd   %xmm2, -136(%rsp)

    # c3 = 1 + |b1-b3|/(b3+1e-36)
    movsd   -96(%rsp), %xmm0
    movsd   -112(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, -144(%rsp)
    movq    -144(%rsp), %rax
    andq    $0x7fffffffffffffff, %rax
    movq    %rax, -144(%rsp)
    movsd   -144(%rsp), %xmm2
    movsd   -112(%rsp), %xmm0
    addsd   .one_over_36, %xmm0
    divsd   %xmm0, %xmm2
    addsd   .one, %xmm2
    movsd   %xmm2, -152(%rsp)

    # Right face: (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd   .d01, %xmm5
    movsd   %xmm5, -160(%rsp)

    movsd   -136(%rsp), %xmm6
    mulsd   .d06, %xmm6
    movsd   %xmm6, -168(%rsp)

    movsd   -152(%rsp), %xmm7
    mulsd   .d03, %xmm7
    movsd   %xmm7, -176(%rsp)

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -184(%rsp)

    movsd   -160(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -192(%rsp)

    movsd   -168(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -200(%rsp)

    movsd   -176(%rsp), %xmm8
    movsd   -184(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -208(%rsp)

    movsd   -8(%rsp), %xmm0
    movsd   -16(%rsp), %xmm1
    movsd   -24(%rsp), %xmm2
    movsd   -32(%rsp), %xmm3
    movsd   -40(%rsp), %xmm4

    # p1 = (2*s0-7*s1+11*s2)/6
    movsd   %xmm0, %xmm6
    addsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm1, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm8
    divsd   .six, %xmm8
    movsd   %xmm8, -216(%rsp)

    # p2 = (-s1+5*s2+2*s3)/6
    movsd   .zero, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .six, %xmm6
    movsd   %xmm6, -224(%rsp)

    # p3 = (2*s2+5*s3-s4)/6
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .zero, %xmm7
    movsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .six, %xmm6
    movsd   %xmm6, -232(%rsp)

    movsd   -192(%rsp), %xmm5
    movsd   -216(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   -200(%rsp), %xmm7
    movsd   -224(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   -208(%rsp), %xmm7
    movsd   -232(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -240(%rsp)

    movsd   (%r8), %xmm6
    movsd   -240(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   .one, %xmm7
    movsd   (%r8), %xmm8
    subsd   %xmm8, %xmm7
    movsd   -24(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -248(%rsp)

    # Left face: (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd   .d03, %xmm5
    movsd   %xmm5, -256(%rsp)

    movsd   -136(%rsp), %xmm6
    mulsd   .d06, %xmm6
    movsd   %xmm6, -264(%rsp)

    movsd   -152(%rsp), %xmm7
    mulsd   .d01, %xmm7
    movsd   %xmm7, -272(%rsp)

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -280(%rsp)

    movsd   -256(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -288(%rsp)

    movsd   -264(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -296(%rsp)

    movsd   -272(%rsp), %xmm8
    movsd   -280(%rsp), %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, -304(%rsp)

    # p1 = (-s0+5*s1+2*s2)/6
    movsd   .zero, %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .six, %xmm6
    movsd   %xmm6, -312(%rsp)

    # p2 = (2*s1+5*s2-s3)/6
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .zero, %xmm7
    movsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .six, %xmm6
    movsd   %xmm6, -320(%rsp)

    # p3 = (11*s2-7*s3+2*s4)/6
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm3, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm8
    divsd   .six, %xmm8
    movsd   %xmm8, -328(%rsp)

    movsd   -288(%rsp), %xmm5
    movsd   -312(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   -296(%rsp), %xmm7
    movsd   -320(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   -304(%rsp), %xmm7
    movsd   -328(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -336(%rsp)

    movsd   (%r8), %xmm6
    movsd   -336(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   .one, %xmm7
    movsd   (%r8), %xmm8
    subsd   %xmm8, %xmm7
    movsd   -24(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -344(%rsp)

    # Monotonicity check:
    movsd   -248(%rsp), %xmm0
    movsd   -24(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   -24(%rsp), %xmm0
    movsd   -344(%rsp), %xmm1
    movsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm3, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lno_change
    movsd   -24(%rsp), %xmm2
    movsd   %xmm2, -248(%rsp)
    movsd   %xmm2, -344(%rsp)
    jmp     .Lstore

.Lno_change:

.Lstore:
    movsd   -248(%rsp), %xmm0
    movsd   %xmm0, (%r11, %r12, 8)

    movsd   -344(%rsp), %xmm0
    movsd   %xmm0, (%r10, %r12, 8)

    addl    $1, %r12d
    cmpl    $6, %r12d
    jle     .Lvar_loop

    movsd   (%r10), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r10)

    movsd   32(%r10), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r10)

    movsd   (%r11), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r11)

    movsd   32(%r11), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r11)

    addl    $1, %eax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_weno, .-spark_weno
