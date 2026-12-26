    .text
    .globl spark_weno

spark_weno:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8 = qp

    # Save arguments to callee-saved registers
    movq %rdi, %r15        # n
    movq %rsi, %r12        # q
    movq %rdx, %r13        # flat
    movq %rcx, %r14        # qm
    movq %r8, %rbx         # qp

    # Broadcast scalars for clamping
    vbroadcastsd %xmm0, %ymm10
    vbroadcastsd %xmm1, %ymm11

    xorl %eax, %eax        # i = 0

.Lloop_i:
    cmpq %r15, %rax
    jge .Lend

    # Process variables 0..6
    xorl %r9d, %r9d
.Lloop_v:
    cmpl $7, %r9d
    jge .Lafter_v

    # Compute base offset for this cell: 56*i + 8*v
    movq %rax, %r10
    imulq $56, %r10, %r10
    movslq %r9d, %r11
    shlq $3, %r11
    addq %r11, %r10
    # r10 = 56*i + 8*v, and actual q pointer offset = 112 (two guard cells) + that
    leaq 112(%r12,%r10), %r10   # r10 = &q[i] base for variable v

    # Load s0..s4
    movsd -112(%r10), %xmm0     # s0 = cell i-2
    movsd -56(%r10), %xmm1      # s1 = cell i-1
    movsd (%r10), %xmm2         # s2 = cell i
    movsd 56(%r10), %xmm3       # s3 = cell i+1
    movsd 112(%r10), %xmm4      # s4 = cell i+2

    # ---- Compute b1 ----
    # t = s0 - 2*s1 + s2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5        # t
    # u = s0 - 4*s1 + 3*s2
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    subsd %xmm7, %xmm6        # s0 - 4*s1
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7        # u
    # b1 = 13/12*t^2 + 0.25*u^2
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8        # b1
    movsd %xmm8, %xmm5        # save b1

    # ---- Compute b2 ----
    # t = s1 - 2*s2 + s3
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    subsd %xmm7, %xmm6        # t
    # u = s1 - s3
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7        # u
    # b2 = 13/12*t^2 + 0.25*u^2
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8        # b2
    movsd %xmm8, %xmm6        # save b2

    # ---- Compute b3 ----
    # t = s2 - 2*s3 + s4
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    subsd %xmm8, %xmm7        # t
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8        # 3*s2
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9        # 4*s3
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8        # u
    # b3 = 13/12*t^2 + 0.25*u^2
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L13_12(%rip), %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd .L0_25(%rip), %xmm10
    addsd %xmm10, %xmm9       # b3
    movsd %xmm9, %xmm7        # save b3

    # ---- tau = |b1 - b3| ----
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .L_abs_mask(%rip), %xmm8   # tau

    # ---- Update b1,b2,b3 ----
    # b1 = 1 + tau/(b1+eps)
    movsd %xmm5, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm5       # b1

    # b2 = 1 + tau/(b2+eps)
    movsd %xmm6, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm6       # b2

    # b3 = 1 + tau/(b3+eps)
    movsd %xmm7, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm7       # b3

    # ---- Compute up ----
    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd .L_0_1(%rip), %xmm8
    mulsd %xmm5, %xmm8        # a1
    movsd .L_0_6(%rip), %xmm9
    mulsd %xmm6, %xmm9        # a2
    movsd .L_0_3(%rip), %xmm10
    mulsd %xmm7, %xmm10       # a3

    # inv = 1/(a1+a2+a3)
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    movsd .L_one(%rip), %xmm12
    divsd %xmm11, %xmm12      # inv

    # p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm0, %xmm13
    mulsd .L_2_6(%rip), %xmm13
    movsd %xmm1, %xmm14
    mulsd .L_m7_6(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm2, %xmm14
    mulsd .L_11_6(%rip), %xmm14
    addsd %xmm14, %xmm13      # p1

    # p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm1, %xmm14
    mulsd .L_m1_6(%rip), %xmm14
    movsd %xmm2, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm14      # p2

    # p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15       # p3

    # up = inv*(a1*p1 + a2*p2 + a3*p3)
    mulsd %xmm8, %xmm13
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm12, %xmm13      # up pre-flatten

    # up = f*up + (1-f)*s2
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # f
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1        # 1-f
    mulsd %xmm13, %xmm0       # f*up
    mulsd %xmm2, %xmm1        # (1-f)*s2
    addsd %xmm0, %xmm1        # up
    movsd %xmm1, %xmm8        # save up

    # ---- Compute um ----
    # a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    movsd .L_0_3(%rip), %xmm9
    mulsd %xmm5, %xmm9        # a1
    movsd .L_0_6(%rip), %xmm10
    mulsd %xmm6, %xmm10       # a2
    movsd .L_0_1(%rip), %xmm11
    mulsd %xmm7, %xmm11       # a3

    # inv for um
    movsd %xmm9, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm11, %xmm12
    movsd .L_one(%rip), %xmm13
    divsd %xmm12, %xmm13      # inv

    # p1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm0, %xmm14       # reload s0 (but xmm0 was f, reload from memory)
    movq %rax, %r10
    imulq $56, %r10, %r10
    movslq %r9d, %r11
    shlq $3, %r11
    addq %r11, %r10
    leaq 112(%r12,%r10), %r10
    movsd -112(%r10), %xmm0   # s0
    movsd -56(%r10), %xmm1    # s1
    movsd (%r10), %xmm2       # s2
    movsd 56(%r10), %xmm3     # s3
    movsd 112(%r10), %xmm4    # s4

    movsd %xmm0, %xmm14
    mulsd .L_m1_6(%rip), %xmm14
    movsd %xmm1, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm14      # p1

    # p2 = 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm1, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm2, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15       # p2

    # p3 = 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm2, %xmm0
    mulsd .L_11_6(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd .L_m7_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    mulsd .L_2_6(%rip), %xmm1
    addsd %xmm1, %xmm0        # p3

    # um = inv*(a1*p1 + a2*p2 + a3*p3)
    mulsd %xmm9, %xmm14
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    mulsd %xmm13, %xmm14      # um pre-flatten

    # um = f*um + (1-f)*s2
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # f
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm14, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1        # um
    movsd %xmm1, %xmm9        # save um

    # ---- Quench: (up-s2)*(s2-um) <= 0 ? ----
    movsd %xmm8, %xmm0
    subsd %xmm2, %xmm0        # up - s2
    movsd %xmm2, %xmm1
    subsd %xmm9, %xmm1        # s2 - um
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lskip_quench
    movsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
.Lskip_quench:

    # Store to qp and qm
    movq %rax, %r10
    imulq $56, %r10, %r10
    movslq %r9d, %r11
    shlq $3, %r11
    addq %r11, %r10
    movq %rbx, %rcx
    addq %r10, %rcx
    movsd %xmm8, (%rcx)       # qp[7*i+v]
    movq %r14, %rcx
    addq %r10, %rcx
    movsd %xmm9, (%rcx)       # qm[7*i+v]

    incq %r9
    jmp .Lloop_v

.Lafter_v:
    # Clamp density and pressure for qp and qm
    movq %rax, %r10
    imulq $56, %r10, %r10
    movq %rbx, %rcx
    addq %r10, %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm10, %xmm0
    jae .Lskip_dens_qp
    movsd %xmm10, (%rcx)
.Lskip_dens_qp:
    movsd 32(%rcx), %xmm0
    ucomisd %xmm11, %xmm0
    jae .Lskip_pres_qp
    movsd %xmm11, 32(%rcx)
.Lskip_pres_qp:

    movq %r14, %rcx
    addq %r10, %rcx
    movsd (%rcx), %xmm0
    ucomisd %xmm10, %xmm0
    jae .Lskip_dens_qm
    movsd %xmm10, (%rcx)
.Lskip_dens_qm:
    movsd 32(%rcx), %xmm0
    ucomisd %xmm11, %xmm0
    jae .Lskip_pres_qm
    movsd %xmm11, 32(%rcx)
.Lskip_pres_qm:

    incq %rax
    jmp .Lloop_i

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.L13_12:  .double 1.0833333333333333
.L0_25:   .double 0.25
.L_eps:   .double 1e-36
.L_one:   .double 1.0
.L_0_1:   .double 0.1
.L_0_6:   .double 0.6
.L_0_3:   .double 0.3
.L_2_6:   .double 0.3333333333333333
.L_m7_6:  .double -1.1666666666666667
.L_11_6:  .double 1.8333333333333333
.L_m1_6:  .double -0.16666666666666666
.L_5_6:   .double 0.8333333333333334
.L_abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
