    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r15         # n
    movq %rsi, %r12         # s0
    movq %rdx, %r13         # s
    movq %rcx, %r14         # flux
    movsd %xmm0, %xmm8      # dt
    movsd %xmm1, %xmm9      # dx
    movsd %xmm2, %xmm10     # c1
    movsd %xmm3, %xmm11     # c2
    movsd %xmm4, %xmm12     # c3
    movsd %xmm5, %xmm13     # smalldens
    movsd %xmm6, %xmm14     # smalle

    # coeff = c3 * dt / dx
    movsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, %xmm15

    xorq %rbx, %rbx

.Lloop:
    cmpq %r15, %rbx
    jge .Ldone

    movq %rbx, %rax
    imulq $48, %rax
    leaq (%r12,%rax), %r8   # s0 + i*48
    leaq (%r13,%rax), %r9   # s  + i*48

    # Build conserved values on stack (two arrays of 5, each as double)
    subq $80, %rsp

    # From s0
    movsd 0(%r8), %xmm0
    movsd %xmm0, 0(%rsp)           # dens

    movsd 0(%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, 8(%rsp)           # dens*vx

    movsd 0(%r8), %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, 16(%rsp)          # dens*vy

    movsd 0(%r8), %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, 24(%rsp)          # dens*vz

    movsd 0(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    movsd %xmm0, 32(%rsp)          # dens*etot

    # From s (current state)
    movsd 0(%r9), %xmm0
    movsd %xmm0, 40(%rsp)

    movsd 0(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, 48(%rsp)

    movsd 0(%r9), %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, 56(%rsp)

    movsd 0(%r9), %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, 64(%rsp)

    movsd 0(%r9), %xmm0
    mulsd 32(%r9), %xmm0
    movsd %xmm0, 72(%rsp)

    # Compute flux difference
    movq %rbx, %rcx
    imulq $40, %rcx
    leaq (%r14,%rcx), %r10         # left face
    leaq 40(%r10), %r11            # right face

    vmovupd 0(%r10), %ymm6
    vmovsd  32(%r10), %xmm7
    vmovupd 0(%r11), %ymm8
    vmovsd  32(%r11), %xmm9

    vsubpd %ymm6, %ymm8, %ymm8
    vsubsd %xmm7, %xmm9, %xmm9

    vbroadcastsd %xmm15, %ymm0
    vmulpd %ymm0, %ymm8, %ymm8
    vmulsd %xmm15, %xmm9, %xmm9

    # Extract lanes for scalar use
    vextractf128 $1, %ymm8, %xmm11  # diff[2], diff[3]
    vpermilpd $1, %xmm8, %xmm10     # diff[1]

    # new dens
    movsd 0(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm8, %xmm2
    subsd %xmm2, %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, 0(%r9)
    movsd %xmm0, %xmm5             # save new density

    # new vx
    movsd 8(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm10, %xmm0            # diff[1]
    divsd %xmm5, %xmm0
    movsd %xmm0, 8(%r9)

    # new vy
    movsd 16(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm11, %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 16(%r9)

    # new vz
    movsd 24(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    vpermilpd $1, %xmm11, %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 24(%r9)

    # new etot
    movsd 32(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm9, %xmm0
    divsd %xmm5, %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 32(%r9)

    # new eint = max(etot - 0.5*(vx^2+vy^2+vz^2), smalle)
    movsd 32(%r9), %xmm0
    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lhalf(%rip), %xmm1
    subsd %xmm1, %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 40(%r9)

    addq $80, %rsp
    incq %rbx
    jmp .Lloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5

    .text
    .size spark_rkupdate, .-spark_rkupdate
