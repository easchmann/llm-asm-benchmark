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

    # Load f = flat[i]
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm12   # f

    # Process variables 0..6
    xorl %r9d, %r9d
.Lloop_v:
    cmpl $7, %r9d
    jge .Lafter_v

    # Compute base offset for this cell: 56*i + 8*v
    movq %rax, %r10
    imulq $56, %r10, %r10
    movl %r9d, %r11d
    shlq $3, %r11d
    movq %r11, %r11
    addq %r11, %r10
    addq %r12, %r10           # r10 = &q[7*i + v] (relative to q, which is offset by 2 cells)

    # Since q is offset by 2 cells (7*2=14 doubles), actual address is q + 14*8 + 56*i + 8*v
    # But Q(i,v) = q[7*(i+2)+v], so offset = 7*8*(i+2) + 8*v = 56*i + 112 + 8*v
    # Our base r10 already has q + 56*i, so we need to add 112
    # Actually, q points to cell -2, so q[0] is cell -2. We need cells i-2..i+2
    # For cell i-2: offset = 7*8*(i) = 56*i from q (since cell -2 is offset 0)
    # So cells:
    # s0 = q + 56*i          (cell i-2)
    # s1 = q + 56*i + 56     (cell i-1)
    # s2 = q + 56*i + 112    (cell i)
    # s3 = q + 56*i + 168    (cell i+1)
    # s4 = q + 56*i + 224    (cell i+2)

    # Load s0..s4
    movsd (%r10), %xmm0       # s0
    movsd 56(%r10), %xmm1     # s1
    movsd 112(%r10), %xmm2    # s2
    movsd 168(%r10), %xmm3    # s3
    movsd 224(%r10), %xmm4    # s4

    # ---- Compute b1 ----
    # t = s0 - 2*s1 + s2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5        # t in xmm5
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
    addsd %xmm6, %xmm7        # u in xmm7
    # b1 = 13/12*t^2 + 0.25*u^2
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8        # t^2
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9        # u^2
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8        # b1 in xmm8
    movsd %xmm8, %xmm5        # save b1

    # ---- Compute b2 ----
    # t = s1 - 2*s2 + s3
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    subsd %xmm7, %xmm6        # t in xmm6
    # u = s1 - s3
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7        # u in xmm7
    # b2 = 13/12*t^2 + 0.25*u^2
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8        # b2 in xmm8

    # ---- Compute b3 ----
    # t = s2 - 2*s3 + s4
    movsd %xmm2, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    subsd %xmm7, %xmm6        # t in xmm6
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7        # 3*s2
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9        # 4*s3
    subsd %xmm9, %xmm7
    addsd %xmm4, %xmm7        # u in xmm7
    # b3 = 13/12*t^2 + 0.25*u^2
    movsd %xmm6, %xmm9
    mulsd %xmm6, %xmm9
    mulsd .L13_12(%rip), %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    mulsd .L0_25(%rip), %xmm10
    addsd %xmm10, %xmm9       # b3 in xmm9

    # ---- tau = |b1 - b3| ----
    movsd %xmm5, %xmm6
    subsd %xmm9, %xmm6
    andpd .L_abs_mask(%rip), %xmm6   # tau in xmm6

    # ---- Update b1,b2,b3 ----
    # b1 = 1 + tau/(b1 + eps)
    movsd %xmm5, %xmm7
    addsd .L_eps(%rip), %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    addsd .L_one(%rip), %xmm8
    movsd %xmm8, %xmm5        # b1

    # b2 = 1 + tau/(b2 + eps)
    movsd %xmm8, %xmm7        # save b1
    movsd %xmm8, %xmm14       # b1
    movsd %xmm8, %xmm10       # b1 extra
    movsd %xmm8, %xmm11       # b1 extra
    movsd %xmm8, %xmm13       # b1 extra
    # recompute b2 from scratch since we lost it. Instead, save b2 before.
    # To fix: save b1,b2,b3 in callee-saved regs or stack. Let's redo carefully:
    # We'll save b1,b2,b3 on stack
    subq $24, %rsp
    movsd %xmm5, 0(%rsp)      # b1
    movsd %xmm8, 8(%rsp)     # but xmm8 now has b1 result, need original b2
    # This is getting messy. Let me restructure: save original b1,b2,b3 first.
    # I'll redo this section properly:

    # Recompute b2 from scratch (we still have s1,s2,s3,s4 in xmm1-xmm4)
    # b2 calc again:
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    subsd %xmm7, %xmm6        # t
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7        # u
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .L13_12(%rip), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .L0_25(%rip), %xmm9
    addsd %xmm9, %xmm8        # b2
    movsd %xmm8, %xmm10       # save b2

    # b3 recompute
    movsd %xmm2, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm6, %xmm9
    mulsd .L13_12(%rip), %xmm9
    movsd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    mulsd .L0_25(%rip), %xmm11
    addsd %xmm11, %xmm9       # b3
    movsd %xmm9, %xmm12       # save b3

    # Now we have b1 in xmm5, b2 in xmm10, b3 in xmm12
    # tau in xmm6

    # Update all three
    # b1 = 1 + tau/(b1+eps)
    movsd %xmm5, %xmm7
    addsd .L_eps(%rip), %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    addsd .L_one(%rip), %xmm8
    movsd %xmm8, %xmm5

    # b2 = 1 + tau/(b2+eps)
    movsd %xmm10, %xmm7
    addsd .L_eps(%rip), %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    addsd .L_one(%rip), %xmm8
    movsd %xmm8, %xmm10

    # b3 = 1 + tau/(b3+eps)
    movsd %xmm12, %xmm7
    addsd .L_eps(%rip), %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    addsd .L_one(%rip), %xmm8
    movsd %xmm8, %xmm12

    # Now we have: b1=xmm5, b2=xmm10, b3=xmm12

    # ---- Compute up ----
    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd .L_0_1(%rip), %xmm7
    mulsd %xmm5, %xmm7        # a1
    movsd .L_0_6(%rip), %xmm8
    mulsd %xmm10, %xmm8       # a2
    movsd .L_0_3(%rip), %xmm9
    mulsd %xmm12, %xmm9       # a3

    # inv = 1/(a1+a2+a3)
    movsd %xmm7, %xmm6
    addsd %xmm8, %xmm6
    addsd %xmm9, %xmm6
    movsd .L_one(%rip), %xmm13
    divsd %xmm6, %xmm13       # inv

    # part1 = 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm0, %xmm6
    mulsd .L_2_6(%rip), %xmm6
    movsd %xmm1, %xmm14
    mulsd .L_m7_6(%rip), %xmm14
    addsd %xmm14, %xmm6
    movsd %xmm2, %xmm14
    mulsd .L_11_6(%rip), %xmm14
    addsd %xmm14, %xmm6       # part1 in xmm6

    # part2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm1, %xmm14
    mulsd .L_m1_6(%rip), %xmm14
    movsd %xmm2, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm14      # part2 in xmm14

    # part3 = 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15       # part3 in xmm15

    # up = inv * (a1*part1 + a2*part2 + a3*part3)
    mulsd %xmm7, %xmm6        # a1*part1
    mulsd %xmm8, %xmm14       # a2*part2
    addsd %xmm14, %xmm6
    mulsd %xmm9, %xmm15       # a3*part3
    addsd %xmm15, %xmm6
    mulsd %xmm13, %xmm6       # up (before flatten) in xmm6

    # up = f*up + (1-f)*s2
    movsd %xmm12, %xmm0       # load f (but xmm12 now has b3, need to reload f)
    # Load f again
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # f
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1        # 1-f
    mulsd %xmm6, %xmm0        # f*up
    mulsd %xmm2, %xmm1        # (1-f)*s2
    addsd %xmm0, %xmm1        # up final in xmm1

    # Save up, we'll need s2 and um comparison later
    movsd %xmm1, %xmm8        # up

    # ---- Compute um ----
    # a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    movsd .L_0_3(%rip), %xmm7
    mulsd %xmm5, %xmm7        # a1
    movsd .L_0_6(%rip), %xmm9
    mulsd %xmm10, %xmm9       # a2
    movsd .L_0_1(%rip), %xmm13
    mulsd %xmm12, %xmm13      # a3

    # inv = 1/(a1+a2+a3)
    movsd %xmm7, %xmm6
    addsd %xmm9, %xmm6
    addsd %xmm13, %xmm6
    movsd .L_one(%rip), %xmm14
    divsd %xmm6, %xmm14       # inv

    # part1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm0, %xmm6
    # Wait, xmm0 was clobbered. Reload s0..s4 since we clobbered them
    # Better to save s0..s4 earlier. Let's reload from memory:
    movq %rax, %r10
    imulq $56, %r10, %r10
    addq %r12, %r10
    movl %r9d, %r11d
    shlq $3, %r11d
    movq %r11, %r11
    addq %r11, %r10
    movsd (%r10), %xmm0        # s0
    movsd 56(%r10), %xmm1      # s1
    movsd 112(%r10), %xmm2     # s2
    movsd 168(%r10), %xmm3     # s3
    movsd 224(%r10), %xmm4     # s4

    # part1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm0, %xmm6
    mulsd .L_m1_6(%rip), %xmm6
    movsd %xmm1, %xmm15
    mulsd .L_5_6(%rip), %xmm15
    addsd %xmm15, %xmm6
    movsd %xmm2, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    addsd %xmm15, %xmm6       # part1 in xmm6

    # part2 = 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm1, %xmm15
    mulsd .L_2_6(%rip), %xmm15
    movsd %xmm2, %xmm0
    mulsd .L_5_6(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm3, %xmm0
    mulsd .L_m1_6(%rip), %xmm0
    addsd %xmm0, %xmm15       # part2 in xmm15

    # part3 = 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm2, %xmm0
    mulsd .L_11_6(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd .L_m7_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    mulsd .L_2_6(%rip), %xmm1
    addsd %xmm1, %xmm0       # part3 in xmm0

    # um = inv * (a1*part1 + a2*part2 + a3*part3)
    mulsd %xmm7, %xmm6
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm6
    mulsd %xmm13, %xmm0
    addsd %xmm0, %xmm6
    mulsd %xmm14, %xmm6       # um before flatten

    # um = f*um + (1-f)*s2
    # Load f again
    movq %rax, %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # f
    movsd .L_one(%rip), %xmm1
    subsd %xmm0, %xmm1        # 1-f
    mulsd %xmm6, %xmm0        # f*um
    mulsd %xmm2, %xmm1        # (1-f)*s2
    addsd %xmm0, %xmm1        # um final in xmm1
    movsd %xmm1, %xmm9        # save um

    # ---- Check (up-s2)*(s2-um) <= 0 ----
    movsd %xmm8, %xmm0
    subsd %xmm2, %xmm0        # up - s2
    movsd %xmm2, %xmm1
    subsd %xmm9, %xmm1        # s2 - um
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lskip_quench
    movsd %xmm2, %xmm8        # up = s2
    movsd %xmm2, %xmm9        # um = s2
.Lskip_quench:

    # Store to qp and qm
    movq %rax, %r10
    imulq $56, %r10, %r10
    movl %r9d, %r11d
    shlq $3, %r11d
    movq %r11, %r11
    addq %r11, %r10
    movq %rbx, %rcx
    addq %r10, %rcx
    movsd %xmm8, (%rcx)       # qp[7*i+v] = up
    movq %r14, %rcx
    addq %r10, %rcx
    movsd %xmm9, (%rcx)       # qm[7*i+v] = um

    incq %r9
    jmp .Lloop_v

.Lafter_v:
    # Apply clamps for density (v=0) and pressure (v=4)
    movq %rax, %r10
    imulq $56, %r10, %r10
    movq %rbx, %rcx
    addq %r10, %rcx
    movsd (%rcx), %xmm0       # qp[7*i+0] density
    ucomisd %xmm10, %xmm0
    jae .Lskip_dens_qp
    movsd %xmm10, (%rcx)
.Lskip_dens_qp:
    movsd 32(%rcx), %xmm0     # qp[7*i+4] pressure
    ucomisd %xmm11, %xmm0
    jae .Lskip_pres_qp
    movsd %xmm11, 32(%rcx)
.Lskip_pres_qp:

    movq %r14, %rcx
    addq %r10, %rcx
    movsd (%rcx), %xmm0       # qm[7*i+0] density
    ucomisd %xmm10, %xmm0
    jae .Lskip_dens_qm
    movsd %xmm10, (%rcx)
.Lskip_dens_qm:
    movsd 32(%rcx), %xmm0     # qm[7*i+4] pressure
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
