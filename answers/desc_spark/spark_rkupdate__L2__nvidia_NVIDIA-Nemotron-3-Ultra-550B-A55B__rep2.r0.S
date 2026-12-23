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
    movabs rax, 0x3ff0000000000000      # 1.0 as double
    movq   xmm8, rax
    divsd  xmm8, xmm1                   # xmm8 = 1.0 / dx

    # Compute theta = c3 * dt
    movsd  xmm7, xmm4                   # xmm7 = c3
    mulsd  xmm7, xmm0                   # xmm7 = theta = c3 * dt

    # Load constant 0.5 into xmm4 (reuse c3 register)
    movabs rax, 0x3fe0000000000000      # 0.5 as double
    movq   xmm4, rax                    # xmm4 = 0.5

    # Set up flux pointer for face i+1 (Fp = flux + 40 bytes)
    mov    r8, rcx
    add    r8, 40                       # 5 doubles * 8 bytes = 40

    # Check if n == 0
    test   rdi, rdi
    jz     .Lend

.Lloop:
    # ---- Load s0 (cell i) ----
    movsd  xmm9,  [rsi]                 # rho0
    movsd  xmm10, [rsi+8]               # vx0
    movsd  xmm11, [rsi+16]              # vy0
    movsd  xmm12, [rsi+24]              # vz0
    movsd  xmm13, [rsi+32]              # q0

    # ---- Compute U0 = rho0 * (1, vx0, vy0, vz0, q0) ----
    mulsd  xmm10, xmm9                  # rho0 * vx0
    mulsd  xmm11, xmm9                  # rho0 * vy0
    mulsd  xmm12, xmm9                  # rho0 * vz0
    mulsd  xmm13, xmm9                  # rho0 * q0
    # xmm9 = rho0, xmm10 = rho0*vx0, xmm11 = rho0*vy0, xmm12 = rho0*vz0, xmm13 = rho0*q0

    # ---- Multiply U0 by a (c1) ----
    mulsd  xmm9,  xmm2
    mulsd  xmm10, xmm2
    mulsd  xmm11, xmm2
    mulsd  xmm12, xmm2
    mulsd  xmm13, xmm2
    # xmm9..xmm13 = a * U0

    # ---- Load s (cell i) and add b * Us ----
    movsd  xmm14, [rdx]                 # rho_s
    movsd  xmm15, xmm14
    mulsd  xmm15, xmm3                  # b * rho_s
    addsd  xmm9,  xmm15                 # U[0] += b*rho_s

    movsd  xmm15, [rdx+8]               # vx_s
    mulsd  xmm15, xmm14                 # rho_s * vx_s
    mulsd  xmm15, xmm3                  # b * rho_s * vx_s
    addsd  xmm10, xmm15                 # U[1]

    movsd  xmm15, [rdx+16]              # vy_s
    mulsd  xmm15, xmm14
    mulsd  xmm15, xmm3
    addsd  xmm11, xmm15                 # U[2]

    movsd  xmm15, [rdx+24]              # vz_s
    mulsd  xmm15, xmm14
    mulsd  xmm15, xmm3
    addsd  xmm12, xmm15                 # U[3]

    movsd  xmm15, [rdx+32]              # q_s
    mulsd  xmm15, xmm14
    mulsd  xmm15, xmm3
    addsd  xmm13, xmm15                 # U[4]

    # ---- Subtract theta * DF, where DF = (Fp - Fm) / dx ----
    # Component 0 (mass)
    movsd  xmm15, [r8]                  # Fp_0
    subsd  xmm15, [rcx]                 # Fp_0 - Fm_0
    mulsd  xmm15, xmm8                  # * inv_dx
    mulsd  xmm15, xmm7                  # * theta
    subsd  xmm9,  xmm15                 # U[0] -= theta*DF_0

    # Component 1 (x-momentum)
    movsd  xmm15, [r8+8]
    subsd  xmm15, [rcx+8]
    mulsd  xmm15, xmm8
    mulsd  xmm15, xmm7
    subsd  xmm10, xmm15

    # Component 2 (y-momentum)
    movsd  xmm15, [r8+16]
    subsd  xmm15, [rcx+16]
    mulsd  xmm15, xmm8
    mulsd  xmm15, xmm7
    subsd  xmm11, xmm15

    # Component 3 (z-momentum)
    movsd  xmm15, [r8+24]
    subsd  xmm15, [rcx+24]
    mulsd  xmm15, xmm8
    mulsd  xmm15, xmm7
    subsd  xmm12, xmm15

    # Component 4 (energy)
    movsd  xmm15, [r8+32]
    subsd  xmm15, [rcx+32]
    mulsd  xmm15, xmm8
    mulsd  xmm15, xmm7
    subsd  xmm13, xmm15

    # ---- Now U = (rho_tilde, m_tilde, E_tilde) in xmm9..xmm13 ----
    # rho_plus = max(rho_tilde, smalldens)
    maxsd  xmm9, xmm5

    # u_plus = m_tilde / rho_plus
    divsd  xmm10, xmm9                  # ux_plus
    divsd  xmm11, xmm9                  # uy_plus
    divsd  xmm12, xmm9                  # uz_plus

    # q_plus = E_tilde / rho_plus, then max with smalle
    divsd  xmm13, xmm9                  # q_plus
    maxsd  xmm13, xmm6                  # q_plus = max(q_plus, smalle)

    # k_plus = 0.5 * (ux^2 + uy^2 + uz^2)
    movsd  xmm15, xmm10                 # ux
    mulsd  xmm15, xmm10                 # ux^2
    movsd  xmm0,  xmm11                 # uy
    mulsd  xmm0,  xmm11                 # uy^2
    addsd  xmm15, xmm0
    movsd  xmm0,  xmm12                 # uz
    mulsd  xmm0,  xmm12                 # uz^2
    addsd  xmm15, xmm0
    mulsd  xmm15, xmm4                  # *0.5 = k_plus

    # e_plus = max(smalle, q_plus - k_plus)
    movsd  xmm0,  xmm13                 # q_plus
    subsd  xmm0,  xmm15                 # q_plus - k_plus
    maxsd  xmm0,  xmm6                  # e_plus

    # ---- Store updated state to s ----
    movsd  [rdx],     xmm9              # rho_plus
    movsd  [rdx+8],   xmm10             # ux_plus
    movsd  [rdx+16],  xmm11             # uy_plus
    movsd  [rdx+24],  xmm12             # uz_plus
    movsd  [rdx+32],  xmm13             # q_plus
    movsd  [rdx+40],  xmm0              # e_plus

    # ---- Advance pointers ----
    add    rsi, 48                      # s0 += 6*8
    add    rdx, 48                      # s  += 6*8
    add    rcx, 40                      # flux (Fm) += 5*8
    add    r8,  40                      # flux (Fp) += 5*8

    dec    rdi
    jnz    .Lloop

.Lend:
    ret
.size spark_rkupdate, .-spark_rkupdate
