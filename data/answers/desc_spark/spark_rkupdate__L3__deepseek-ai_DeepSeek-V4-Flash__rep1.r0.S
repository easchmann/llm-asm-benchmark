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

    # Precompute dt/dx in xmm15
    movsd %xmm8, %xmm0
    divsd %xmm9, %xmm0
    mulsd %xmm12, %xmm0     # c3 * dt/dx
    movsd %xmm0, %xmm15

    # Initialize loop counter
    xorq %rbx, %rbx         # i = 0

.Lloop:
    cmpq %r15, %rbx
    jge .Ldone

    # Cell base address: i * 48 bytes (6 doubles)
    movq %rbx, %rax
    imulq $48, %rax
    leaq (%r12,%rax), %r8   # s0 + i*6*8
    leaq (%r13,%rax), %r9   # s   + i*6*8

    # Load s0 values [0..5]
    vmovupd 0(%r8), %ymm0   # dens, vx, vy, vz, etot
    vmovsd  40(%r8), %xmm1  # eint

    # Load s values [0..4] (we ignore eint from s)
    vmovupd 0(%r9), %ymm2   # dens, vx, vy, vz from s

    # Build conserved quantities from s0:
    # momentum = dens * vel
    vpermq $0x00, %ymm0, %ymm3   # broadcast dens
    vmulpd %ymm0, %ymm3, %ymm4   # dens*dens
    # Actually we need: density, density*vx etc. but s0 already has density and velocities.
    # We'll directly use them, but we need density*momentum components:
    vpermq $0x00, %ymm0, %ymm3   # dens (broadcast)
    vpermq $0x55, %ymm0, %ymm5   # vx
    vpermq $0xaa, %ymm0, %ymm6   # vy
    vpermq $0xff, %ymm0, %ymm7   # vz
    vmulpd %ymm3, %ymm5, %ymm5   # dens*vx
    vmulpd %ymm3, %ymm6, %ymm6   # dens*vy
    vmulpd %ymm3, %ymm7, %ymm7   # dens*vz
    vpermq $0x00, %ymm0, %ymm3   # dens
    vmulpd %ymm0, %ymm3, %ymm4   # dens * etot (energy value)

    # Build conserved from s similarly
    vpermq $0x00, %ymm2, %ymm3   # dens (from s)
    vpermq $0x55, %ymm2, %ymm10  # vx
    vpermq $0xaa, %ymm2, %ymm11  # vy
    vpermq $0xff, %ymm2, %ymm12  # vz
    vmulpd %ymm3, %ymm10, %ymm10 # dens*vx
    vmulpd %ymm3, %ymm11, %ymm11 # dens*vy
    vmulpd %ymm3, %ymm12, %ymm12 # dens*vz
    vpermq $0x00, %ymm2, %ymm3
    vmulpd %ymm2, %ymm3, %ymm13  # dens * etot

    # Now we have:
    # s0_conserved = [dens0, dens0*vx0, dens0*vy0, dens0*vz0, dens0*etot0]
    # we already have dens0 in ymm3? Actually we need them in a tuple: let's store them in memory
    # But better use registers and combine later.

    # Load fluxes for left face f = i
    movq %rbx, %rcx
    imulq $40, %rcx
    leaq (%r14,%rcx), %r10  # flux + i*5*8

    # Load fluxes for right face f = i+1
    movq %rbx, %rdx
    incq %rdx
    imulq $40, %rdx
    leaq (%r14,%rdx), %r11  # flux + (i+1)*5*8

    # Load left flux (5 doubles)
    vmovupd 0(%r10), %ymm6  # four components
    vmovsd  32(%r10), %xmm7 # fifth

    # Load right flux (5 doubles)
    vmovupd 0(%r11), %ymm8
    vmovsd  32(%r11), %xmm9

    # Compute difference: right - left
    vsubpd %ymm6, %ymm8, %ymm8
    vsubsd %xmm7, %xmm9, %xmm9

    # Multiply by (c3*dt/dx) = xmm15
    # Apply to 4 components
    vbroadcastsd %xmm15, %ymm3
    vmulpd %ymm3, %ymm8, %ymm8

    # Apply to fifth component
    vmulsd %xmm15, %xmm9, %xmm9

    # Now add c1*s0_conserved + c2*s_conserved - flux_diff
    # We already have in registers but let's compute properly:
    # We'll reconstruct from the loaded values:
    # For density: dens0 * c1 + dens_s * c2 - flux_diff[0]
    # For momentum: (dens0*vx0)*c1 + (dens_s*vx_s)*c2 - flux_diff[1] etc.
    # We'll do it step by step.

    # Density component (index 0)
    vmovsd 0(%r8), %xmm0    # dens0
    vmovsd 0(%r9), %xmm1    # dens_s
    mulsd %xmm10, %xmm0     # c1 * dens0
    mulsd %xmm11, %xmm1     # c2 * dens_s
    addsd %xmm1, %xmm0
    # subtract flux_diff[0] (which is in ymm8 first lane)
    vmovsd %xmm8, %xmm2      # low lane
    subsd %xmm2, %xmm0      # new dens_pre
    # clamp to smalldens
    maxsd %xmm13, %xmm0
    movsd %xmm0, %xmm15     # save new_dens

    # Momentum x (index 1)
    vmovsd 8(%r8), %xmm0    # vx0
    vmovsd 0(%r8), %xmm1    # dens0
    mulsd %xmm1, %xmm0      # dens0*vx0
    mulsd %xmm10, %xmm0     # c1*...
    vmovsd 8(%r9), %xmm1    # vx_s
    vmovsd 0(%r9), %xmm2    # dens_s
    mulsd %xmm2, %xmm1      # dens_s*vx_s
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # subtract flux_diff[1]
    vmovsd 8(%r8), %xmm1    # placeholders
    # Instead use extract from ymm8: lane 1
    vpermq $0x00, %ymm8, %ymm2
    vextractf128 $1, %ymm8, %xmm3
    vmovsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm15, %xmm0     # new_vx
    movsd %xmm0, 8(%r9)

    # Momentum y (index 2)
    vmovsd 16(%r8), %xmm0   # vy0
    vmovsd 0(%r8), %xmm1    # dens0
    mulsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    vmovsd 16(%r9), %xmm1   # vy_s
    vmovsd 0(%r9), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # subtract flux_diff[2]
    vpermq $0x00, %ymm8, %ymm2
    vextractf128 $1, %ymm8, %xmm3
    vmovsd 8(%xmm3), %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 16(%r9)

    # Momentum z (index 3)
    vmovsd 24(%r8), %xmm0   # vz0
    vmovsd 0(%r8), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    vmovsd 24(%r9), %xmm1
    vmovsd 0(%r9), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # subtract flux_diff[3]
    vpermq $0x00, %ymm8, %ymm2
    vextractf128 $1, %ymm8, %xmm3
    vmovsd 16(%xmm3), %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 24(%r9)

    # Energy (index 4) = density*etot
    vmovsd 32(%r8), %xmm0   # etot0
    vmovsd 0(%r8), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    vmovsd 32(%r9), %xmm1
    vmovsd 0(%r9), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    # subtract flux_diff[4] in xmm9
    subsd %xmm9, %xmm0
    divsd %xmm15, %xmm0     # new etot
    maxsd %xmm14, %xmm0     # at least smalle
    movsd %xmm0, 32(%r9)

    # Internal energy: etot - 0.5*(vx^2+vy^2+vz^2)
    # vx, vy, vz already in 8,16,24 offsets of r9
    vmovsd 8(%r9), %xmm0
    vmulsd %xmm0, %xmm0, %xmm1   # vx^2
    vmovsd 16(%r9), %xmm2
    vmulsd %xmm2, %xmm2, %xmm3   # vy^2
    vaddsd %xmm1, %xmm3, %xmm1
    vmovsd 24(%r9), %xmm2
    vmulsd %xmm2, %xmm2, %xmm3   # vz^2
    vaddsd %xmm1, %xmm3, %xmm1
    # multiply by 0.5
    vmulsd .Lhalf(%rip), %xmm1, %xmm1
    vmovsd 32(%r9), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0   # etot - half*speed^2
    maxsd %xmm14, %xmm0          # clamp
    movsd %xmm0, 40(%r9)

    # Store new density (already in xmm15)
    movsd %xmm15, 0(%r9)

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
.size spark_rkupdate, .-spark_rkupdate
