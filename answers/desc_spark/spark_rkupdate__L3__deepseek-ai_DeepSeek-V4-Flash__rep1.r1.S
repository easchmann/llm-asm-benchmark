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

    # Cell base address: i * 48 bytes (6 doubles)
    movq %rbx, %rax
    imulq $48, %rax
    leaq (%r12,%rax), %r8   # s0 + i*6*8
    leaq (%r13,%rax), %r9   # s   + i*6*8

    # Load s0 values: [0..4] in ymm0, [5] in xmm1
    vmovupd 0(%r8), %ymm0
    vmovsd  40(%r8), %xmm1

    # Load s values: [0..4] (ignore s[5])
    vmovupd 0(%r9), %ymm2

    # Broadcast density from s0 (ymm3)
    vpermq $0x00, %ymm0, %ymm3   # dens0, dens0, dens0, dens0 (only first 4 lanes)
    # We need 5 lanes; we'll handle the fifth separately.

    # Build conserved quantities from s0:
    # Lane 0: dens0
    # Lane 1: dens0 * vx0
    # Lane 2: dens0 * vy0
    # Lane 3: dens0 * vz0
    # Lane 4: dens0 * etot0 (we'll use scalar for the 5th)
    vpermq $0x55, %ymm0, %ymm4   # vx
    vpermq $0xaa, %ymm0, %ymm5   # vy
    vpermq $0xff, %ymm0, %ymm6   # vz
    vmulpd %ymm3, %ymm4, %ymm4   # dens0*vx0
    vmulpd %ymm3, %ymm5, %ymm5   # dens0*vy0
    vmulpd %ymm3, %ymm6, %ymm6   # dens0*vz0
    vpermq $0x00, %ymm0, %ymm3   # dens0 (broadcast)
    vmulpd %ymm0, %ymm3, %ymm7   # dens0*[dens0 (error) - we need etot at lane 4] - fix below
    # Actually ymm0 lanes: [dens0, vx, vy, vz], lane4 is dens0*vx? That's wrong.
    # We will compute the fifth component separately.

    # Better approach: build all five conserved components for s0 and s in memory
    # Use stack for temporary storage
    subq $80, %rsp   # space for two 5-double arrays
    # Store s0 conserved
    vmovsd %xmm3, 0(%rsp)          # dens0
    vmovsd %xmm4, 8(%rsp)          # dens0*vx0
    vmovsd %xmm5, 16(%rsp)         # dens0*vy0
    vmovsd %xmm6, 24(%rsp)         # dens0*vz0
    # Compute dens0 * etot0 (using scalar)
    vmovsd 0(%r8), %xmm1           # dens0
    vmovsd 32(%r8), %xmm0          # etot0
    vmulsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, 32(%rsp)          # dens0*etot0

    # Build s conserved
    vpermq $0x00, %ymm2, %ymm3     # dens_s
    vpermq $0x55, %ymm2, %ymm4
    vpermq $0xaa, %ymm2, %ymm5
    vpermq $0xff, %ymm2, %ymm6
    vmulpd %ymm3, %ymm4, %ymm4     # dens_s*vx_s
    vmulpd %ymm3, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vmovsd 0(%r9), %xmm1           # dens_s
    vmovsd 32(%r9), %xmm0          # etot_s
    vmulsd %xmm1, %xmm0, %xmm0

    # Store s conserved to 40(%rsp)
    vmovsd %xmm3, 40(%rsp)         # dens_s
    vmovsd %xmm4, 48(%rsp)         # dens_s*vx_s
    vmovsd %xmm5, 56(%rsp)         # dens_s*vy_s
    vmovsd %xmm6, 64(%rsp)         # dens_s*vz_s
    movsd %xmm0, 72(%rsp)          # dens_s*etot_s

    # Load fluxes
    movq %rbx, %rcx
    imulq $40, %rcx
    leaq (%r14,%rcx), %r10         # flux + i*5*8 (left face)
    leaq 40(%r10), %r11            # flux + (i+1)*5*8

    # Load left flux (5 doubles)
    vmovupd 0(%r10), %ymm6
    vmovsd  32(%r10), %xmm7

    # Load right flux
    vmovupd 0(%r11), %ymm8
    vmovsd  32(%r11), %xmm9

    # Difference right - left for first 4
    vsubpd %ymm6, %ymm8, %ymm8
    vsubsd %xmm7, %xmm9, %xmm9

    # Multiply by coeff (xmm15)
    vbroadcastsd %xmm15, %ymm0
    vmulpd %ymm0, %ymm8, %ymm8
    vmulsd %xmm15, %xmm9, %xmm9

    # Now compute new conserved quantities and store directly to s
    # For each component k (0..4):
    # new = c1*s0_cons[k] + c2*s_cons[k] - flux_diff[k]
    # We'll do scalar loop for simplicity (5 iterations unrolled)

    # Density (k=0)
    vmovsd 0(%rsp), %xmm0          # s0_cons[0]
    vmulsd %xmm10, %xmm0, %xmm0    # c1*s0_cons[0]
    vmovsd 40(%rsp), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm8, %xmm1            # flux_diff[0]
    vsubsd %xmm1, %xmm0, %xmm0
    vmaxsd %xmm13, %xmm0, %xmm0    # max with smalldens
    movsd %xmm0, 0(%r9)            # store new density
    movsd %xmm0, %xmm5             # save new density for later divisions

    # Momentum x (k=1)
    vmovsd 8(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 48(%rsp), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # extract flux_diff[1] from ymm8 (lane 1)
    vextractf128 $1, %ymm8, %xmm1
    vmovsd %xmm1, %xmm2            # just to get lane 0 of high half
    vsubsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0     # new vx
    movsd %xmm0, 8(%r9)

    # Momentum y (k=2)
    vmovsd 16(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 56(%rsp), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm8, %xmm1
    vmovsd 8(%xmm1), %xmm2         # offset 8 in high half => lane 2
    vsubsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0
    movsd %xmm0, 16(%r9)

    # Momentum z (k=3)
    vmovsd 24(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 64(%rsp), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm8, %xmm1
    vmovsd 16(%xmm1), %xmm2        # lane 3
    vsubsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0
    movsd %xmm0, 24(%r9)

    # Energy (k=4)
    vmovsd 32(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 72(%rsp), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vsubsd %xmm9, %xmm0, %xmm0     # flux_diff[4] is in xmm9
    vdivsd %xmm5, %xmm0, %xmm0
    vmaxsd %xmm14, %xmm0, %xmm0    # at least smalle
    movsd %xmm0, 32(%r9)

    # Compute internal energy: etot - 0.5*(vx^2+vy^2+vz^2)
    vmovsd 8(%r9), %xmm0
    vmulsd %xmm0, %xmm0, %xmm1     # vx^2
    vmovsd 16(%r9), %xmm2
    vmulsd %xmm2, %xmm2, %xmm3     # vy^2
    vaddsd %xmm1, %xmm3, %xmm1
    vmovsd 24(%r9), %xmm2
    vmulsd %xmm2, %xmm2, %xmm3     # vz^2
    vaddsd %xmm1, %xmm3, %xmm1
    vmulsd .Lhalf(%rip), %xmm1, %xmm1
    vmovsd 32(%r9), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmaxsd %xmm14, %xmm0, %xmm0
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
.size spark_rkupdate, .-spark_rkupdate
