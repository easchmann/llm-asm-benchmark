.section .rodata
.align 8
half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Arguments (System V AMD64):
    #   rdi = n (long)
    #   rsi = s0 (const double*)
    #   rdx = s (double*)
    #   rcx = flux (const double*)
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1 (a)
    #   xmm3 = c2 (b)
    #   xmm4 = c3
    #   xmm5 = smalldens (rho_min)
    #   xmm6 = smalle (e_min)

    # theta = c3 * dt
    vmulsd  %xmm0, %xmm4, %xmm7       # xmm7 = theta
    # load 0.5 into xmm4 (reuse xmm4)
    vmovsd  half(%rip), %xmm4

    # flux_ip1 = flux + 40 (5 doubles * 8 bytes)
    lea     40(%rcx), %r8

    test    %rdi, %rdi
    jz      .Ldone

.Lloop:
    # Load rho0 and rho_s
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm8             # rho_s

    # Component 0: mass
    vmovsd  (%r8), %xmm9              # flux_ip1 mass
    vmovsd  (%rcx), %xmm10            # flux_i mass
    vsubsd  %xmm9, %xmm10, %xmm9      # flux_ip1 - flux_i
    vdivsd  %xmm9, %xmm1, %xmm9       # DF_0 = (flux_ip1 - flux_i) / dx
    # U_0 = a*rho0 + b*rho_s - theta*DF_0
    vmovsd  %xmm0, %xmm10             # rho0
    vmulsd  %xmm2, %xmm10, %xmm10     # a*rho0
    vmovsd  %xmm8, %xmm11             # rho_s
    vmulsd  %xmm3, %xmm11, %xmm11     # b*rho_s
    vaddsd  %xmm11, %xmm10, %xmm10    # a*rho0 + b*rho_s
    vmulsd  %xmm7, %xmm9, %xmm9       # theta*DF_0
    vsubsd  %xmm10, %xmm9, %xmm10     # U_0 (rho_tilde) in xmm10

    # Component 1: x-momentum
    vmovsd  8(%rsi), %xmm9            # v0_x
    vmovsd  8(%rdx), %xmm11           # v_s_x
    # U0_1 = rho0 * v0_x
    vmovsd  %xmm0, %xmm12
    vmulsd  %xmm9, %xmm12, %xmm12     # rho0*v0_x
    # Us_1 = rho_s * v_s_x
    vmovsd  %xmm8, %xmm13
    vmulsd  %xmm11, %xmm13, %xmm13    # rho_s*v_s_x
    # DF_1
    vmovsd  8(%r8), %xmm9             # flux_ip1 momx
    vmovsd  8(%rcx), %xmm11           # flux_i momx
    vsubsd  %xmm9, %xmm11, %xmm9
    vdivsd  %xmm9, %xmm1, %xmm9       # DF_1
    # U_1 = a*U0_1 + b*Us_1 - theta*DF_1
    vmulsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm7, %xmm9, %xmm9
    vsubsd  %xmm12, %xmm9, %xmm11     # U_1 in xmm11

    # Component 2: y-momentum
    vmovsd  16(%rsi), %xmm9           # v0_y
    vmovsd  16(%rdx), %xmm12          # v_s_y
    # U0_2 = rho0 * v0_y
    vmovsd  %xmm0, %xmm13
    vmulsd  %xmm9, %xmm13, %xmm13
    # Us_2 = rho_s * v_s_y
    vmovsd  %xmm8, %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    # DF_2
    vmovsd  16(%r8), %xmm9
    vmovsd  16(%rcx), %xmm12
    vsubsd  %xmm9, %xmm12, %xmm9
    vdivsd  %xmm9, %xmm1, %xmm9
    # U_2
    vmulsd  %xmm2, %xmm13, %xmm13
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm7, %xmm9, %xmm9
    vsubsd  %xmm13, %xmm9, %xmm12     # U_2 in xmm12

    # Component 3: z-momentum
    vmovsd  24(%rsi), %xmm9           # v0_z
    vmovsd  24(%rdx), %xmm13          # v_s_z
    # U0_3 = rho0 * v0_z
    vmovsd  %xmm0, %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    # Us_3 = rho_s * v_s_z
    vmovsd  %xmm8, %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    # DF_3
    vmovsd  24(%r8), %xmm13
    vmovsd  24(%rcx), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm13
    vdivsd  %xmm13, %xmm1, %xmm13
    # U_3
    vmulsd  %xmm2, %xmm14, %xmm14
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm14, %xmm14
    vmulsd  %xmm7, %xmm13, %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13    # U_3 in xmm13

    # Component 4: energy
    # DF_4
    vmovsd  32(%r8), %xmm14
    vmovsd  32(%rcx), %xmm15
    vsubsd  %xmm14, %xmm15, %xmm14
    vdivsd  %xmm14, %xmm1, %xmm14     # DF_4
    # U0_4 = rho0 * q0
    vmovsd  32(%rsi), %xmm15
    vmulsd  %xmm0, %xmm15, %xmm15     # U0_4
    # Us_4 = rho_s * q_s
    vmovsd  32(%rdx), %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9       # Us_4
    # U_4 = a*U0_4 + b*Us_4 - theta*DF_4
    vmulsd  %xmm2, %xmm15, %xmm15
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15
    vmulsd  %xmm7, %xmm14, %xmm14
    vsubsd  %xmm15, %xmm14, %xmm14    # U_4 in xmm14

    # Now:
    # xmm10 = rho_tilde
    # xmm11 = m_tilde_x
    # xmm12 = m_tilde_y
    # xmm13 = m_tilde_z
    # xmm14 = E_tilde

    # rho_plus = max(rho_tilde, rho_min)
    vmovsd  %xmm10, %xmm15
    vmaxsd  %xmm15, %xmm5, %xmm15     # xmm15 = rho_plus
    vmovsd  %xmm15, (%rdx)            # store rho_plus

    # u_x = m_tilde_x / rho_plus
    vmovsd  %xmm11, %xmm9
    vdivsd  %xmm9, %xmm15, %xmm9
    vmovsd  %xmm9, 8(%rdx)            # store u_x
    # k_sum = u_x^2
    vmulsd  %xmm9, %xmm9, %xmm10      # xmm10 = k_sum

    # u_y
    vmovsd  %xmm12, %xmm9
    vdivsd  %xmm9, %xmm15, %xmm9
    vmovsd  %xmm9, 16(%rdx)
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm10, %xmm10     # k_sum += u_y^2

    # u_z
    vmovsd  %xmm13, %xmm9
    vdivsd  %xmm9, %xmm15, %xmm9
    vmovsd  %xmm9, 24(%rdx)
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm10, %xmm10     # k_sum += u_z^2

    # k_plus = 0.5 * k_sum
    vmulsd  %xmm4, %xmm10, %xmm10     # xmm10 = k_plus

    # q_plus = max(e_min, E_tilde / rho_plus)
    vmovsd  %xmm14, %xmm9
    vdivsd  %xmm9, %xmm15, %xmm9
    vmaxsd  %xmm9, %xmm6, %xmm9       # xmm9 = q_plus
    vmovsd  %xmm9, 32(%rdx)           # store q_plus

    # e_plus = max(e_min, q_plus - k_plus)
    vsubsd  %xmm9, %xmm10, %xmm9
    vmaxsd  %xmm9, %xmm6, %xmm9
    vmovsd  %xmm9, 40(%rdx)           # store e_plus

    # Advance pointers to next cell
    add     $48, %rsi                 # s0 += 6*8
    add     $48, %rdx                 # s  += 6*8
    add     $40, %rcx                 # flux_i += 5*8
    add     $40, %r8                  # flux_ip1 += 5*8
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret
.size spark_rkupdate, .-spark_rkupdate
