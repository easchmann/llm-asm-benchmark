.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Register usage (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = s0 (const double*)
    # rdx = s (double*)
    # rcx = flux (const double*)
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1 (a)
    # xmm3 = c2 (b)
    # xmm4 = c3 (c)
    # xmm5 = smalldens
    # xmm6 = smalle
    #
    # We'll use:
    # xmm7 = theta = c3 * dt
    # xmm8 = inv_dx = 1.0 / dx
    # xmm4 = 0.5 (after theta computed, reuse xmm4)
    # xmm2, xmm3, xmm5, xmm6, xmm7, xmm8 kept as constants
    # xmm9..xmm13 = U components (rho, mx, my, mz, E)
    # xmm14 = rho_s (density from s)
    # xmm15 = temporary
    # xmm0, xmm1 = temporaries (dt, dx no longer needed after setup)
    # r8 = flux pointer for face i+1 (Fp)
    # rdi = loop counter (n)
    # rsi, rdx, rcx = s0, s, flux (face i) pointers

    # Compute inv_dx = 1.0 / dx
    movq $0x3ff0000000000000, %rax      # 1.0 as double
    movq %rax, %xmm8
    divsd %xmm1, %xmm8                  # xmm8 = 1.0 / dx

    # Compute theta = c3 * dt
    movsd %xmm4, %xmm7                  # xmm7 = c3
    mulsd %xmm0, %xmm7                  # xmm7 = theta = c3 * dt

    # Load constant 0.5 into xmm4 (reuse c3 register)
    movq $0x3fe0000000000000, %rax      # 0.5 as double
    movq %rax, %xmm4                    # xmm4 = 0.5

    # Set up flux pointer for face i+1 (Fp = flux + 40 bytes)
    mov %rcx, %r8
    addq $40, %r8                       # 5 doubles * 8 bytes = 40

    # Check if n == 0
    test %rdi, %rdi
    jz .Lend

.Lloop:
    # ---- Load s0 (cell i) ----
    movsd (%rsi), %xmm9                 # rho0
    movsd 8(%rsi), %xmm10               # vx0
    movsd 16(%rsi), %xmm11              # vy0
    movsd 24(%rsi), %xmm12              # vz0
    movsd 32(%rsi), %xmm13              # q0

    # ---- Compute U0 = rho0 * (1, vx0, vy0, vz0, q0) ----
    mulsd %xmm9, %xmm10                 # rho0 * vx0
    mulsd %xmm9, %xmm11                 # rho0 * vy0
    mulsd %xmm9, %xmm12                 # rho0 * vz0
    mulsd %xmm9, %xmm13                 # rho0 * q0
    # xmm9 = rho0, xmm10 = rho0*vx0, xmm11 = rho0*vy0, xmm12 = rho0*vz0, xmm13 = rho0*q0

    # ---- Multiply U0 by a (c1) ----
    mulsd %xmm2, %xmm9
    mulsd %xmm2, %xmm10
    mulsd %xmm2, %xmm11
    mulsd %xmm2, %xmm12
    mulsd %xmm2, %xmm13
    # xmm9..xmm13 = a * U0

    # ---- Load s (cell i) and add b * Us ----
    movsd (%rdx), %xmm14                # rho_s
    movsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15                 # b * rho_s
    addsd %xmm15, %xmm9                 # U[0] += b*rho_s

    movsd 8(%rdx), %xmm15               # vx_s
    mulsd %xmm14, %xmm15                # rho_s * vx_s
    mulsd %xmm3, %xmm15                 # b * rho_s * vx_s
    addsd %xmm15, %xmm10                # U[1]

    movsd 16(%rdx), %xmm15              # vy_s
    mulsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm11                # U[2]

    movsd 24(%rdx), %xmm15              # vz_s
    mulsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm12                # U[3]

    movsd 32(%rdx), %xmm15              # q_s
    mulsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm13                # U[4]

    # ---- Subtract theta * DF, where DF = (Fp - Fm) / dx ----
    # Component 0 (mass)
    movsd (%r8), %xmm15                 # Fp_0
    subsd (%rcx), %xmm15                # Fp_0 - Fm_0
    mulsd %xmm8, %xmm15                 # * inv_dx
    mulsd %xmm7, %xmm15                 # * theta
    subsd %xmm15, %xmm9                 # U[0] -= theta*DF_0

    # Component 1 (x-momentum)
    movsd 8(%r8), %xmm15
    subsd 8(%rcx), %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    subsd %xmm15, %xmm10

    # Component 2 (y-momentum)
    movsd 16(%r8), %xmm15
    subsd 16(%rcx), %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    subsd %xmm15, %xmm11

    # Component 3 (z-momentum)
    movsd 24(%r8), %xmm15
    subsd 24(%rcx), %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    subsd %xmm15, %xmm12

    # Component 4 (energy)
    movsd 32(%r8), %xmm15
    subsd 32(%rcx), %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    subsd %xmm15, %xmm13

    # ---- Now U = (rho_tilde, m_tilde, E_tilde) in xmm9..xmm13 ----
    # rho_plus = max(rho_tilde, smalldens)
    maxsd %xmm5, %xmm9

    # u_plus = m_tilde / rho_plus
    divsd %xmm9, %xmm10                 # ux_plus
    divsd %xmm9, %xmm11                 # uy_plus
    divsd %xmm9, %xmm12                 # uz_plus

    # q_plus = E_tilde / rho_plus, then max with smalle
    divsd %xmm9, %xmm13                 # q_plus
    maxsd %xmm6, %xmm13                 # q_plus = max(q_plus, smalle)

    # k_plus = 0.5 * (ux^2 + uy^2 + uz^2)
    movsd %xmm10, %xmm15                # ux
    mulsd %xmm10, %xmm15                # ux^2
    movsd %xmm11, %xmm0                 # uy
    mulsd %xmm11, %xmm0                 # uy^2
    addsd %xmm0, %xmm15
    movsd %xmm12, %xmm0                 # uz
    mulsd %xmm12, %xmm0                 # uz^2
    addsd %xmm0, %xmm15
    mulsd %xmm4, %xmm15                 # *0.5 = k_plus

    # e_plus = max(smalle, q_plus - k_plus)
    movsd %xmm13, %xmm0                 # q_plus
    subsd %xmm15, %xmm0                 # q_plus - k_plus
    maxsd %xmm6, %xmm0                  # e_plus

    # ---- Store updated state to s ----
    movsd %xmm9, (%rdx)                 # rho_plus
    movsd %xmm10, 8(%rdx)               # ux_plus
    movsd %xmm11, 16(%rdx)              # uy_plus
    movsd %xmm12, 24(%rdx)              # uz_plus
    movsd %xmm13, 32(%rdx)              # q_plus
    movsd %xmm0, 40(%rdx)               # e_plus

    # ---- Advance pointers ----
    addq $48, %rsi                      # s0 += 6*8
    addq $48, %rdx                      # s  += 6*8
    addq $40, %rcx                      # flux (Fm) += 5*8
    addq $40, %r8                       # flux (Fp) += 5*8

    decq %rdi
    jnz .Lloop

.Lend:
    ret
.size spark_rkupdate, .-spark_rkupdate
