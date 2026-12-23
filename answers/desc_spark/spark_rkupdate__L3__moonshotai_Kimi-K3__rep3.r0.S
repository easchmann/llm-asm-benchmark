    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
    .p2align 4
spark_rkupdate:
    # Arguments (System V AMD64):
    #   rdi  = n
    #   rsi  = s0
    #   rdx  = s
    #   rcx  = flux
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
    #   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    # xmm4 <- t = c3 * dt / dx
    vmulsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm1, %xmm4, %xmm4

    xorl    %eax, %eax              # i = 0
    xorl    %r8d, %r8d              # byte offset into s0 / s  (48 * i)
    xorl    %r9d, %r9d              # byte offset into flux    (40 * i)

    .p2align 4
.Lcell_loop:
    # Conserved values from s0: rho0 * (1, u, v, w, E)
    vmovsd   (%rsi,%r8), %xmm7              # rho0
    vmulsd   8(%rsi,%r8), %xmm7,  %xmm8
    vmulsd  16(%rsi,%r8), %xmm7,  %xmm9
    vmulsd  24(%rsi,%r8), %xmm7,  %xmm10
    vmulsd  32(%rsi,%r8), %xmm7,  %xmm11

    # Conserved values from s: rho1 * (1, u, v, w, E)
    # (internal energy of s is never read)
    vmovsd   (%rdx,%r8), %xmm12             # rho1
    vmulsd   8(%rdx,%r8), %xmm12, %xmm13
    vmulsd  16(%rdx,%r8), %xmm12, %xmm14
    vmulsd  24(%rdx,%r8), %xmm12, %xmm15
    vmulsd  32(%rdx,%r8), %xmm12, %xmm0

    # U = c1*U0 + c2*U1, component by component
    vmulsd  %xmm2,  %xmm7,  %xmm7
    vmulsd  %xmm3,  %xmm12, %xmm12
    vaddsd  %xmm12, %xmm7,  %xmm7           # mass

    vmulsd  %xmm2,  %xmm8,  %xmm8
    vmulsd  %xmm3,  %xmm13, %xmm13
    vaddsd  %xmm13, %xmm8,  %xmm8           # x-momentum

    vmulsd  %xmm2,  %xmm9,  %xmm9
    vmulsd  %xmm3,  %xmm14, %xmm14
    vaddsd  %xmm14, %xmm9,  %xmm9           # y-momentum

    vmulsd  %xmm2,  %xmm10, %xmm10
    vmulsd  %xmm3,  %xmm15, %xmm15
    vaddsd  %xmm15, %xmm10, %xmm10          # z-momentum

    vmulsd  %xmm2,  %xmm11, %xmm11
    vmulsd  %xmm3,  %xmm0,  %xmm0
    vaddsd  %xmm0,  %xmm11, %xmm11          # energy

    # U -= t * (flux[face i+1] - flux[face i])
    vmovsd  40(%rcx,%r9), %xmm1
    vsubsd   (%rcx,%r9), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1,  %xmm1
    vsubsd  %xmm1, %xmm7,  %xmm7            # new mass

    vmovsd  48(%rcx,%r9), %xmm1
    vsubsd  8(%rcx,%r9), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1,  %xmm1
    vsubsd  %xmm1, %xmm8,  %xmm8            # new x-momentum

    vmovsd  56(%rcx,%r9), %xmm1
    vsubsd  16(%rcx,%r9), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1,  %xmm1
    vsubsd  %xmm1, %xmm9,  %xmm9            # new y-momentum

    vmovsd  64(%rcx,%r9), %xmm1
    vsubsd  24(%rcx,%r9), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1,  %xmm1
    vsubsd  %xmm1, %xmm10, %xmm10           # new z-momentum

    vmovsd  72(%rcx,%r9), %xmm1
    vsubsd  32(%rcx,%r9), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1,  %xmm1
    vsubsd  %xmm1, %xmm11, %xmm11           # new energy

    # rho_new = max(mass, smalldens)
    vmaxsd  %xmm5, %xmm7, %xmm7

    # inv = 1 / rho_new
    vmovsd  .Lone(%rip), %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12

    # new velocities = momentum / rho_new
    vmulsd  %xmm12, %xmm8,  %xmm8           # vx
    vmulsd  %xmm12, %xmm9,  %xmm9           # vy
    vmulsd  %xmm12, %xmm10, %xmm10          # vz

    # new total energy per mass, floored at smalle
    vmulsd  %xmm12, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11           # E_new

    # new internal energy = max(E_new - 0.5*|v|^2, smalle)
    vmulsd  %xmm8,  %xmm8,  %xmm13          # vx^2
    vmulsd  %xmm9,  %xmm9,  %xmm14          # vy^2
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm10, %xmm10, %xmm14          # vz^2
    vaddsd  %xmm14, %xmm13, %xmm13          # |v|^2
    vmulsd  .Lhalf(%rip), %xmm13, %xmm13    # 0.5*|v|^2
    vsubsd  %xmm13, %xmm11, %xmm14          # E_new - 0.5*|v|^2
    vmaxsd  %xmm6, %xmm14, %xmm14           # e_new

    # store updated state: rho, vx, vy, vz, E, e
    vmovsd  %xmm7,   (%rdx,%r8)
    vmovsd  %xmm8,  8(%rdx,%r8)
    vmovsd  %xmm9, 16(%rdx,%r8)
    vmovsd  %xmm10, 24(%rdx,%r8)
    vmovsd  %xmm11, 32(%rdx,%r8)
    vmovsd  %xmm14, 40(%rdx,%r8)

    addq    $48, %r8
    addq    $40, %r9
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
