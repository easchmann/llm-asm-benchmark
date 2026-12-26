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

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8 = qp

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

    # Compute base offset: 56*i + 8*v
    movq %rax, %r10
    imulq $56, %r10, %r10
    movslq %r9d, %r11
    shlq $3, %r11
    addq %r11, %r10
    # q pointer for cell i: +112 for two guard cells
    leaq 112(%r12,%r10), %r10   # r10 = &q[i] (variable v)

    # Load s0..s4
    movsd -112(%r10), %xmm0     # s0 = cell i-2
    movsd -56(%r10), %xmm1      # s1 = cell i-1
    movsd (%r10), %xmm2         # s2 = cell i
    movsd 56(%r10), %xmm3       # s3 = cell i+1
    movsd 112(%r10), %xmm4      # s4 = cell i+2

    # -- Compute b1 --
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5          # t = s0 - 2*s1 + s2

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    subsd %xmm7, %xmm6          # s0 - 4*s1
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7          # u = s0 - 4*s1 + 3*s2

    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8          # b1
    movsd %xmm8, %xmm5

    # -- Compute b2 --
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    subsd %xmm7, %xmm6          # t = s1 - 2*s2 + s3

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7          # u = s1 - s3

    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8          # b2
    movsd %xmm8, %xmm6

    # -- Compute b3 --
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    subsd %xmm8, %xmm7          # t = s2 - 2*s3 + s4

    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8          # 3*s2
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9          # 4*s3
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8          # u = 3*s2 - 4*s3 + s4

    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L13_12(%rip), %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd .L0_25(%rip), %xmm10
    addsd %xmm10, %xmm9         # b3
    movsd %xmm9, %xmm7

    # -- tau = |b1 - b3| --
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .L_abs_mask(%rip), %xmm8

    # -- Update b1 --
    movsd %xmm5, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm5

    # -- Update b2 --
    movsd %xmm6, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm6

    # -- Update b3 --
    movsd %xmm7, %xmm9
    addsd .L_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .L_one(%rip), %xmm10
    movsd %xmm10, %xmm7

    # -- Compute up --
    movsd .L_0_1(%rip), %xmm8
    mulsd %xmm5, %xmm8        # a1 = 0.1*b1
    movsd .L_0_6(%rip), %xmm9
    mulsd %xmm6, %xmm9        # a2 = 0.6*b2
    movsd .L_0_3(%rip), %xmm10
    mulsd %xmm7, %xmm10       # a3 = 0.3*b3

    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    movsd .L_one(%rip), %xmm12
    divsd %xmm11, %xmm12      # inv = 1/(a1+a2+a3)

    # p1_up
    movsd %xmm0, %xmm13
    mulsd .L_2_6(%rip), %xmm13
    movsd %xmm1, %xmm14
    mulsd .L_m7_6(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm2, %xmm14
    mulsd .L_11_6(%rip), %xmm14
    addsd %xmm14, %xmm13

    # p2_up
    movsd %xmm1, %xmm14
    mulsd .L_m1_6(%rip), %xmm14
    movsd %xmm2, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm14

    # p3_up
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15

    mulsd %xmm8, %xmm13
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm12, %xmm13      # up_pre

    # up = f*up_pre + (1-f)*s2
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # f
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm13, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1        # up
    movsd %xmm1, %xmm8        # save up

    # -- Compute um --
    movsd .L_0_3(%rip), %xmm9
    mulsd %xmm5, %xmm9        # a1 = 0.3*b1
    movsd .L_0_6(%rip), %xmm10
    mulsd %xmm6, %xmm10       # a2 = 0.6*b2
    movsd .L_0_1(%rip), %xmm11
    mulsd %xmm7, %xmm11       # a3 = 0.1*b3

    movsd %xmm9, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm11, %xmm12
    movsd .L_one(%rip), %xmm13
    divsd %xmm12, %xmm13      # inv

    # Reload s0..s4 (some were overwritten)
    leaq 112(%r12,%r10), %r10
    movsd -112(%r10), %xmm0
    movsd -56(%r10), %xmm1
    movsd (%r10), %xmm2
    movsd 56(%r10), %xmm3
    movsd 112(%r10), %xmm4

    # p1_um
    movsd %xmm0, %xmm14
    mulsd .L_m1_6(%rip), %xmm14
    movsd %xmm1, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm14

    # p2_um
    movsd %xmm1, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm2, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15

    # p3_um
    movsd %xmm2, %xmm0
    mulsd .L_11_6(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd .L_m7_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    mulsd .L_2_6(%rip), %xmm1
    addsd %xmm1, %xmm0

    mulsd %xmm9, %xmm14
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    mulsd %xmm13, %xmm14      # um_pre

    # um = f*um_pre + (1-f)*s2
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm14, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1        # um
    movsd %xmm1, %xmm9

    # -- Quench --
    movsd %xmm8, %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lskip_quench
    movsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
.Lskip_quench:

    # Store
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
    # Clamp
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
