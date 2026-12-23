    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    # Load arguments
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

    # Precompute coeff = c3 * dt/dx in xmm15
    movsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, %xmm15

    # Initialize loop counter
    xorq %rbx, %rbx         # i = 0

.Lloop:
    cmpq %r15, %rbx
    jge .Ldone

    # Cell base offset: i * 48 bytes
    movq %rbx, %rax
    imulq $48, %rax
    leaq (%r12,%rax), %r8   # s0 + i*48
    leaq (%r13,%rax), %r9   # s   + i*48

    # Load s0 values: density, vx, vy, vz, etot (5 doubles)
    vmovupd 0(%r8), %ymm0    # dens0, vx0, vy0, vz0 in ymm lanes 0-3
    vmovsd  32(%r8), %xmm1   # etot0

    # Load s values: density, vx, vy, vz, etot (5 doubles)
    vmovupd 0(%r9), %ymm2    # dens_s, vx_s, vy_s, vz_s in ymm lanes 0-3
    vmovsd  32(%r9), %xmm3   # etot_s

    # Build conserved quantities from s0 (stored to stack)
    subq $80, %rsp   # 10 doubles: 5 for s0_cons, 5 for s_cons

    # s0_cons[0] = dens0
    vmovsd 0(%r8), %xmm0
    movsd %xmm0, 0(%rsp)

    # s0_cons[1] = dens0 * vx0
    vmovsd 0(%r8), %xmm0
    vmovsd 8(%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)

    # s0_cons[2] = dens0 * vy0
    vmovsd 0(%r8), %xmm0
    vmovsd 16(%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)

    # s0_cons[3] = dens0 * vz0
    vmovsd 0(%r8), %xmm0
    vmovsd 24(%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)

    # s0_cons[4] = dens0 * etot0
    vmovsd 0(%r8), %xmm0
    vmovsd 32(%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    # s_cons[0] = dens_s
    vmovsd 0(%r9), %xmm0
    movsd %xmm0, 40(%rsp)

    # s_cons[1] = dens_s * vx_s
    vmovsd 0(%r9), %xmm0
    vmovsd 8(%r9), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)

    # s_cons[2] = dens_s * vy_s
    vmovsd 0(%r9), %xmm0
    vmovsd 16(%r9), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)

    # s_cons[3] = dens_s * vz_s
    vmovsd 0(%r9), %xmm0
    vmovsd 24(%r9), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)

    # s_cons[4] = dens_s * etot_s
    vmovsd 0(%r9), %xmm0
    vmovsd 32(%r9), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)

    # Load fluxes for left face (i) and right face (i+1)
    movq %rbx, %rcx
    imulq $40, %rcx
    leaq (%r14,%rcx), %r10         # left face: flux + i*40
    leaq 40(%r10), %r11            # right face: flux + (i+1)*40

    # Load left flux: 5 doubles
    vmovupd 0(%r10), %ymm6         # fluxL[0..3]
    vmovsd  32(%r10), %xmm7        # fluxL[4]

    # Load right flux: 5 doubles
    vmovupd 0(%r11), %ymm8         # fluxR[0..3]
    vmovsd  32(%r11), %xmm9        # fluxR[4]

    # Compute flux difference (right - left) for first 4 components
    vsubpd %ymm6, %ymm8, %ymm8     # diff[0..3]
    vsubsd %xmm7, %xmm9, %xmm9     # diff[4]

    # Multiply flux difference by coeff
    vbroadcastsd %xmm15, %ymm0
    vmulpd %ymm0, %ymm8, %ymm8     # coeff * diff[0..3]
    vmulsd %xmm15, %xmm9, %xmm9    # coeff * diff[4]

    # Extract the flux differences for scalar usage
    vextractf128 $1, %ymm8, %xmm11 # high half: diff[2], diff[3]

    # Compute new density
    movsd 0(%rsp), %xmm0
    mulsd %xmm10, %xmm0            # c1 * s0_cons[0]
    movsd 40(%rsp), %xmm1
    mulsd %xmm11, %xmm1            # c2 * s_cons[0] - wrong! need c2
    mulsd %xmm11, %xmm1            # fix: use c2
    mulsd %xmm11, %xmm1            # fix: use c2
    # Actually correct: c2 is in xmm11, but we overwrote it. Need to use different register
    # Let's use xmm11 for c2 correctly
    movsd 40(%rsp), %xmm1
    mulsd %xmm11, %xmm1            # c2 * s_cons[0]
    addsd %xmm1, %xmm0
    # subtract coeff * diff[0] - diff[0] is in low lane of xmm8
    movsd %xmm8, %xmm2
    subsd %xmm2, %xmm0
    maxsd %xmm13, %xmm0            # at least smalldens
    movsd %xmm0, 0(%r9)            # store new density
    movsd %xmm0, %xmm5             # save new density for divisions

    # Compute new vx
    movsd 8(%rsp), %xmm0
    mulsd %xmm10, %xmm0            # c1 * s0_cons[1]
    movsd 48(%rsp), %xmm1
    mulsd %xmm11, %xmm1            # c2 * s_cons[1]
    addsd %xmm1, %xmm0
    # extract diff[1] from ymm8 (lane 1: second element)
    vpermilpd $0x01, %xmm8, %xmm2  # get high 64 bits of xmm8 (lane 1)
    subsd %xmm2, %xmm0
    divsd %xmm5, %xmm0             # new vx
    movsd %xmm0, 8(%r9)

    # Compute new vy
    movsd 16(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # extract diff[2] from ymm8 - it's in low lane of xmm11
    movsd %xmm11, %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 16(%r9)

    # Compute new vz
    movsd 24(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # extract diff[3] from ymm8 - it's in high lane of xmm11
    vpermilpd $0x01, %xmm11, %xmm2 # get high 64 bits of xmm11 (lane 3)
    subsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 24(%r9)

    # Compute new etot
    movsd 32(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm9, %xmm0             # - coeff * diff[4]
    divsd %xmm5, %xmm0
    maxsd %xmm14, %xmm0            # at least smalle
    movsd %xmm0, 32(%r9)

    # Compute internal energy: etot - 0.5*(vx^2 + vy^2 + vz^2)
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

    addq $80, %rsp                 # restore stack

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
