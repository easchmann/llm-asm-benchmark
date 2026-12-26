.section .rodata
.align 16
const_13_12:    .double 1.0833333333333333
const_1_4:      .double 0.25
const_1e_36:    .double 1e-36
const_1_6:      .double 0.16666666666666666
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_1:        .double 1.0
const_0:        .double 0.0
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_7:        .double 7.0
const_11:       .double 11.0
const_6:        .double 6.0
const_neg1:     .double -1.0
const_sign_mask:.quad 0x7fffffffffffffff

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
    subq    $256, %rsp            # stack frame: 16 for args + 240 for temps

    movsd   %xmm0, 0(%rsp)        # smalldens
    movsd   %xmm1, 8(%rsp)        # smallpres

    movsd   const_13_12(%rip), %xmm2
    movsd   const_1_4(%rip),   %xmm3
    movsd   const_1e_36(%rip), %xmm4
    movsd   const_1_6(%rip),   %xmm5
    movsd   const_0_1(%rip),   %xmm6
    movsd   const_0_6(%rip),   %xmm7
    movsd   const_0_3(%rip),   %xmm8
    movsd   const_1(%rip),     %xmm9
    movsd   const_0(%rip),     %xmm10

    movq    %rdi, %rbx            # n
    movq    %rsi, %r12            # q
    movq    %rdx, %r13            # flat
    movq    %rcx, %r14            # qm
    movq    %r8,  %r15            # qp

    xorq    %rdx, %rdx            # i = 0

.L_loop_i:
    cmpq    %rbx, %rdx
    jge     .L_end_loop_i

    # q_base = q + 56*i
    movq    %rdx, %rax
    imulq   $56, %rax, %r9
    addq    %r12, %r9

    # qm_base = qm + 56*i
    movq    %rdx, %rax
    imulq   $56, %rax, %r10
    addq    %r14, %r10

    # qp_base = qp + 56*i
    movq    %rdx, %rax
    imulq   $56, %rax, %r11
    addq    %r15, %r11

    movsd   (%r13,%rdx,8), %xmm11 # f = flat[i]

    xorq    %rcx, %rcx            # v = 0

.L_loop_v:
    cmpq    $7, %rcx
    jge     .L_end_loop_v

    leaq    (%r9,%rcx,8), %rax    # base address for s0

    movsd   (%rax),         %xmm12 # s0
    movsd   56(%rax),       %xmm13 # s1
    movsd   112(%rax),      %xmm14 # s2
    movsd   168(%rax),      %xmm15 # s3
    movsd   224(%rax),      %xmm0  # s4

    # ----- b1 -----
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm12, %xmm1
    subsd   %xmm13, %xmm1
    subsd   %xmm13, %xmm1
    addsd   %xmm14, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm1            # 13/12 * t1^2
    movsd   %xmm1, 16(%rsp)         # temp_b1_part1

    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm13, %xmm1
    mulsd   const_4(%rip), %xmm1
    movsd   %xmm1, 24(%rsp)         # 4*s1
    movsd   %xmm14, %xmm1
    mulsd   const_3(%rip), %xmm1
    movsd   %xmm1, 32(%rsp)         # 3*s2
    movsd   %xmm12, %xmm1
    subsd   24(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm3, %xmm1            # 1/4 * t2^2
    addsd   16(%rsp), %xmm1
    movsd   %xmm1, 16(%rsp)         # temp_b1

    # ----- b2 -----
    # t1 = s1 - 2*s2 + s3
    movsd   %xmm13, %xmm1
    subsd   %xmm14, %xmm1
    subsd   %xmm14, %xmm1
    addsd   %xmm15, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rsp)         # temp_b2_part1

    # t2 = s1 - s3
    movsd   %xmm13, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   24(%rsp), %xmm1
    movsd   %xmm1, 24(%rsp)         # temp_b2

    # ----- b3 -----
    # t1 = s2 - 2*s3 + s4
    movsd   %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    subsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%rsp)         # temp_b3_part1

    # t2 = 3*s2 - 4*s3 + s4
    movsd   %xmm14, %xmm1
    mulsd   const_3(%rip), %xmm1
    movsd   %xmm1, 40(%rsp)         # 3*s2
    movsd   %xmm15, %xmm1
    mulsd   const_4(%rip), %xmm1
    movsd   %xmm1, 48(%rsp)         # 4*s3
    movsd   40(%rsp), %xmm1
    subsd   48(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 32(%rsp)         # temp_b3

    # ----- tau = |b1 - b3| -----
    movsd   16(%rsp), %xmm1
    subsd   32(%rsp), %xmm1
    movsd   const_sign_mask(%rip), %xmm0
    andpd   %xmm0, %xmm1
    movsd   %xmm1, 40(%rsp)         # temp_tau

    # ----- c1, c2, c3 -----
    # c1 = 1 + tau/(b1+1e-36)
    movsd   16(%rsp), %xmm1
    addsd   %xmm4, %xmm1
    movsd   40(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 48(%rsp)         # temp_c1

    # c2
    movsd   24(%rsp), %xmm1
    addsd   %xmm4, %xmm1
    movsd   40(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 56(%rsp)         # temp_c2

    # c3
    movsd   32(%rsp), %xmm1
    addsd   %xmm4, %xmm1
    movsd   40(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 64(%rsp)         # temp_c3

    # ----- Right face weights -----
    # a1 = 0.1*c1, a2 = 0.6*c2, a3 = 0.3*c3
    movsd   48(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, 72(%rsp)         # temp_a1
    movsd   56(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   %xmm1, 80(%rsp)         # temp_a2
    movsd   64(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    movsd   %xmm1, 88(%rsp)         # temp_a3

    # sum_a = a1+a2+a3
    movsd   72(%rsp), %xmm1
    addsd   80(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 96(%rsp)         # temp_sum_a

    # w1 = a1/sum_a, w2 = a2/sum_a, w3 = a3/sum_a
    movsd   72(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 104(%rsp)        # temp_w1
    movsd   80(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 112(%rsp)        # temp_w2
    movsd   88(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 120(%rsp)        # temp_w3

    # ----- Right face polynomials -----
    # p1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm12, %xmm1
    mulsd   const_2(%rip), %xmm1
    movsd   %xmm13, %xmm0
    mulsd   const_7(%rip), %xmm0
    subsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm0
    mulsd   const_11(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 128(%rsp)        # temp_p1

    # p2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   const_0(%rip), %xmm1
    subsd   %xmm13, %xmm1
    movsd   %xmm14, %xmm0
    mulsd   const_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm0
    mulsd   const_2(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 136(%rsp)        # temp_p2

    # p3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm14, %xmm1
    mulsd   const_2(%rip), %xmm1
    movsd   %xmm15, %xmm0
    mulsd   const_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   224(%rax), %xmm0        # reload s4
    subsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 144(%rsp)        # temp_p3

    # r = w1*p1 + w2*p2 + w3*p3
    movsd   104(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   112(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   120(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)        # temp_r

    # ----- Left face weights -----
    # a1 = 0.3*c1, a2 = 0.6*c2, a3 = 0.1*c3
    movsd   48(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    movsd   %xmm1, 72(%rsp)         # temp_a1
    movsd   56(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   %xmm1, 80(%rsp)         # temp_a2
    movsd   64(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, 88(%rsp)         # temp_a3

    # sum_a
    movsd   72(%rsp), %xmm1
    addsd   80(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 96(%rsp)         # temp_sum_a

    # w1,w2,w3
    movsd   72(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 104(%rsp)        # temp_w1
    movsd   80(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 112(%rsp)        # temp_w2
    movsd   88(%rsp), %xmm1
    divsd   96(%rsp), %xmm1
    movsd   %xmm1, 120(%rsp)        # temp_w3

    # ----- Left face polynomials -----
    # q1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   const_0(%rip), %xmm1
    subsd   %xmm12, %xmm1
    movsd   %xmm13, %xmm0
    mulsd   const_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm0
    mulsd   const_2(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 160(%rsp)        # temp_q1

    # q2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm13, %xmm1
    mulsd   const_2(%rip), %xmm1
    movsd   %xmm14, %xmm0
    mulsd   const_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 168(%rsp)        # temp_q2

    # q3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm14, %xmm1
    mulsd   const_11(%rip), %xmm1
    movsd   %xmm15, %xmm0
    mulsd   const_7(%rip), %xmm0
    subsd   %xmm0, %xmm1
    movsd   224(%rax), %xmm0        # reload s4
    mulsd   const_2(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 176(%rsp)        # temp_q3

    # l = w1*q1 + w2*q2 + w3*q3
    movsd   104(%rsp), %xmm1
    mulsd   160(%rsp), %xmm1
    movsd   112(%rsp), %xmm0
    mulsd   168(%rsp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   120(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsp)        # temp_l

    # ----- Flatten with f -----
    # r = f*r + (1-f)*s2
    movsd   152(%rsp), %xmm1        # r
    mulsd   %xmm11, %xmm1           # f*r
    movsd   %xmm9, %xmm0
    subsd   %xmm11, %xmm0           # 1-f
    mulsd   %xmm14, %xmm0           # (1-f)*s2
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)        # r

    # l = f*l + (1-f)*s2
    movsd   184(%rsp), %xmm1        # l
    mulsd   %xmm11, %xmm1
    movsd   %xmm9, %xmm0
    subsd   %xmm11, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsp)        # l

    # ----- Monotonicity fix -----
    # if (r - s2) * (s2 - l) <= 0 then r = s2, l = s2
    movsd   152(%rsp), %xmm1
    subsd   %xmm14, %xmm1           # r - s2
    movsd   %xmm14, %xmm0
    subsd   184(%rsp), %xmm0        # s2 - l
    mulsd   %xmm0, %xmm1            # (r-s2)*(s2-l)
    ucomisd const_0(%rip), %xmm1
    jbe     .L_monotone_fix         # if <= 0 (including NaN)
    jmp     .L_store

.L_monotone_fix:
    movsd   %xmm14, 152(%rsp)       # r = s2
    movsd   %xmm14, 184(%rsp)       # l = s2

.L_store:
    # store r to qp[7*i+v], l to qm[7*i+v]
    movsd   152(%rsp), %xmm1
    movsd   %xmm1, (%r11,%rcx,8)
    movsd   184(%rsp), %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    incq    %rcx
    jmp     .L_loop_v

.L_end_loop_v:
    # Positivity correction for density (v=0) and pressure (v=4)
    # qm density
    movsd   (%r10), %xmm1
    movsd   0(%rsp), %xmm0          # smalldens
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)
    # qp density
    movsd   (%r11), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)
    # qm pressure (v=4 -> offset 32)
    movsd   32(%r10), %xmm1
    movsd   8(%rsp), %xmm0          # smallpres
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r10)
    # qp pressure
    movsd   32(%r11), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r11)

    incq    %rdx
    jmp     .L_loop_i

.L_end_loop_i:
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_weno, .-spark_weno
