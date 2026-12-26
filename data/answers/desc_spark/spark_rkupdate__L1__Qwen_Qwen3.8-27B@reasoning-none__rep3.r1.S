    .file   "spark_rkupdate.s"
    .globl  spark_rkupdate
    .text
    .p2align 4

spark_rkupdate:
    .cfi_startproc
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    movq    %rsp, %rbp
    .cfi_def_cfa_offset 16

    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    .cfi_adjust_cfa_offset 56
    .cfi_rel_offset %r15, 8
    .cfi_rel_offset %r14, 16
    .cfi_rel_offset %r13, 24
    .cfi_rel_offset %r12, 32
    .cfi_rel_offset %rbx, 40

    subq    $160, %rsp
    .cfi_adjust_cfa_offset 216

    # Save args
    movq    %rdi, -296(%rbp)
    movq    %rsi, -304(%rbp)
    movq    %rdx, -312(%rbp)
    movq    %rcx, -320(%rbp)
    movsd   %xmm0, -328(%rbp)
    movsd   %xmm1, -336(%rbp)
    movsd   %xmm2, -344(%rbp)
    movsd   %xmm3, -352(%rbp)
    movsd   %xmm4, -360(%rbp)
    movsd   %xmm5, -368(%rbp)
    movsd   %xmm6, -376(%rbp)

    # Load pointers
    movq    -304(%rbp), %r12
    movq    -312(%rbp), %r13
    movq    -320(%rbp), %r14

    # Compute factor = c3*dt/dx
    movsd   -328(%rbp), %xmm0
    movsd   -336(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -360(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -16(%rbp)

    # Loop
    movq    -296(%rbp), %r15
    testq   %r15, %r15
    je      .Ldone
    xorl    %ebx, %ebx

.Lloop:
    # Pointers
    movq    %rbx, %rax
    imulq   $48, %rax
    addq    %r12, %rax      # rax = s0_i
    movq    %rbx, %r11
    imulq   $48, %r11
    addq    %r13, %r11      # r11 = s_i
    movq    %rbx, %r10
    imulq   $40, %r10
    addq    %r14, %r10      # r10 = flux_i
    leaq    40(%r10), %r8   # r8 = flux_i1

    # Store base values to stack
    movsd   0(%rax), -24(%rbp)
    movsd   8(%rax), -32(%rbp)
    movsd   16(%rax), -40(%rbp)
    movsd   24(%rax), -48(%rbp)
    movsd   32(%rax), -56(%rbp)
    movsd   0(%r11), -64(%rbp)
    movsd   8(%r11), -72(%rbp)
    movsd   16(%r11), -80(%rbp)
    movsd   24(%r11), -88(%rbp)
    movsd   32(%r11), -96(%rbp)

    # W[0]
    movsd   -24(%rbp), %xmm6
    movsd   -344(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -64(%rbp), %xmm6
    movsd   -352(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   0(%r10), %xmm6
    movsd   0(%r8), %xmm0
    subsd   %xmm0, %xmm6
    movsd   -16(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, -104(%rbp)

    # W[1]
    movsd   -24(%rbp), %xmm6
    movsd   -32(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -344(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -64(%rbp), %xmm6
    movsd   -72(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm7
    movsd   8(%r10), %xmm6
    movsd   8(%r8), %xmm0
    subsd   %xmm0, %xmm6
    movsd   -16(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, -112(%rbp)

    # W[2]
    movsd   -24(%rbp), %xmm6
    movsd   -40(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -344(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -64(%rbp), %xmm6
    movsd   -80(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm7
    movsd   16(%r10), %xmm6
    movsd   16(%r8), %xmm0
    subsd   %xmm0, %xmm6
    movsd   -16(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, -120(%rbp)

    # W[3]
    movsd   -24(%rbp), %xmm6
    movsd   -48(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -344(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -64(%rbp), %xmm6
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm7
    movsd   24(%r10), %xmm6
    movsd   24(%r8), %xmm0
    subsd   %xmm0, %xmm6
    movsd   -16(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, -128(%rbp)

    # W[4]
    movsd   -24(%rbp), %xmm6
    movsd   -56(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -344(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -64(%rbp), %xmm6
    movsd   -96(%rbp), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm7
    movsd   32(%r10), %xmm6
    movsd   32(%r8), %xmm0
    subsd   %xmm0, %xmm6
    movsd   -16(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, -136(%rbp)

    # rho' = max(W[0], smalldens)
    movsd   -104(%rbp), %xmm6
    movsd   -368(%rbp), %xmm7
    maxsd   %xmm7, %xmm6

    # vx' = W[1]/rho'
    movsd   -112(%rbp), %xmm0
    divsd   %xmm6, %xmm0

    # vy' = W[2]/rho'
    movsd   -120(%rbp), %xmm1
    divsd   %xmm6, %xmm1

    # vz' = W[3]/rho'
    movsd   -128(%rbp), %xmm2
    divsd   %xmm6, %xmm2

    # E' = max(W[4]/rho', smalle)
    movsd   -136(%rbp), %xmm3
    divsd   %xmm6, %xmm3
    movsd   -376(%rbp), %xmm4
    maxsd   %xmm4, %xmm3

    # Save E'
    movsd   %xmm3, -144(%rbp)

    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movsd   %xmm0, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm5
    # 0.5 * sum
    movsd   $0x3FEFFFFFFFFFFFFF, %xmm7
    mulsd   %xmm7, %xmm5
    subsd   %xmm5, %xmm3
    movsd   -376(%rbp), %xmm5
    maxsd   %xmm5, %xmm3

    # Store
    movsd   %xmm6, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm1, 16(%r11)
    movsd   %xmm2, 24(%r11)
    movsd   -144(%rbp), 32(%r11)
    movsd   %xmm3, 40(%r11)

    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lloop

.Ldone:
    addq    $160, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_restore %rbp
    ret
    .cfi_endproc
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
