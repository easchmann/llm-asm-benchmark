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

    # Allocate stack space for 6 doubles (48 bytes) to hold U components
    sub     $48, %rsp

    # Preserve constants in registers across the loop.
    #   xmm7 = a
    #   xmm8 = b
    #   xmm9 = theta = c3 * dt
    #   xmm10 = 0.5
    #   xmm1 = dx (already)
    #   xmm5 = rho_min
    #   xmm6 = e_min
    vmulsd  %xmm0, %xmm4, %xmm9       # theta = c3 * dt
    vmovapd %xmm2, %xmm7              # a
    vmovapd %xmm3, %xmm8              # b
    vmovsd  half(%rip), %xmm10        # 0.5

    # flux_ip1 = flux + 40 (5 doubles * 8 bytes)
    lea     40(%rcx), %r8

    test    %rdi, %rdi
    jz      .Ldone

.Lloop:
    # --- Component 0: mass ---
    # rho0, rho_s
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm2             # rho_s
    # sum_ab = a*rho0 + b*rho_s
    vmulsd  %xmm7, %xmm0, %xmm0       # a*rho0
    vmulsd  %xmm8, %xmm2, %xmm2       # b*rho_s
    vaddsd  %xmm2, %xmm0, %xmm0       # sum_ab in xmm0
    vmovsd  %xmm0, 0(%rsp)            # store sum_ab temporarily in U_0 slot

    # DF_0 = (flux_ip1 - flux_i) / dx
    vmovsd  (%rcx), %xmm2             # flux_i mass
    vmovsd  (%r8), %xmm3              # flux_ip1 mass
    vsubsd  %xmm2, %xmm3, %xmm2       # flux_ip1 - flux_i
    vdivsd  %xmm1, %xmm2, %xmm2       # DF_0
    vmulsd  %xmm9, %xmm2, %xmm2       # theta * DF_0

    # U_0 = sum_ab - theta*DF_0
    vmovsd  0(%rsp), %xmm0            # sum_ab
    vsubsd  %xmm2, %xmm0, %xmm0       # U_0
    vmovsd  %xmm0, 0(%rsp)            # store U_0

    # --- Component 1: x-momentum ---
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm2             # rho_s
    vmovsd  8(%rsi), %xmm3            # v0_x
    vmovsd  8(%rdx), %xmm4            # v_s_x
    # U0_1 = rho0 * v0_x, Us_1 = rho_s * v_s_x
    vmulsd  %xmm3, %xmm0, %xmm0       # rho0*v0_x
    vmulsd  %xmm4, %xmm2, %xmm2       # rho_s*v_s_x
    # sum_ab = a*U0_1 + b*Us_1
    vmulsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsp)            # store sum_ab in U_1 slot

    # DF_1
    vmovsd  8(%rcx), %xmm2            # flux_i momx
    vmovsd  8(%r8), %xmm3             # flux_ip1 momx
    vsubsd  %xmm2, %xmm3, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2       # theta*DF_1

    vmovsd  8(%rsp), %xmm0            # sum_ab
    vsubsd  %xmm2, %xmm0, %xmm0       # U_1
    vmovsd  %xmm0, 8(%rsp)            # store U_1

    # --- Component 2: y-momentum ---
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm2             # rho_s
    vmovsd  16(%rsi), %xmm3           # v0_y
    vmovsd  16(%rdx), %xmm4           # v_s_y
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsp)

    vmovsd  16(%rcx), %xmm2
    vmovsd  16(%r8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2

    vmovsd  16(%rsp), %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsp)

    # --- Component 3: z-momentum ---
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm2
    vmovsd  24(%rsi), %xmm3
    vmovsd  24(%rdx), %xmm4
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsp)

    vmovsd  24(%rcx), %xmm2
    vmovsd  24(%r8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2

    vmovsd  24(%rsp), %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsp)

    # --- Component 4: energy ---
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm2
    vmovsd  32(%rsi), %xmm3           # q0
    vmovsd  32(%rdx), %xmm4           # q_s
    vmulsd  %xmm3, %xmm0, %xmm0       # rho0*q0
    vmulsd  %xmm4, %xmm2, %xmm2       # rho_s*q_s
    vmulsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)

    vmovsd  32(%rcx), %xmm2
    vmovsd  32(%r8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2

    vmovsd  32(%rsp), %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)

    # --- Final update for cell ---
    # Load U components from stack
    vmovsd  0(%rsp), %xmm0            # rho_tilde (U_0)
    vmaxsd  %xmm5, %xmm0, %xmm0       # rho_plus = max(rho_tilde, rho_min)
    vmovsd  %xmm0, (%rdx)             # store rho_plus

    # u_x = m_tilde_x / rho_plus
    vmovsd  8(%rsp), %xmm2            # U_1 (m_tilde_x)
    vdivsd  %xmm0, %xmm2, %xmm2       # u_x
    vmovsd  %xmm2, 8(%rdx)            # store u_x
    vmulsd  %xmm2, %xmm2, %xmm3       # k_sum = u_x^2 (in xmm3)

    # u_y
    vmovsd  16(%rsp), %xmm2           # U_2
    vdivsd  %xmm0, %xmm2, %xmm2       # u_y
    vmovsd  %xmm2, 16(%rdx)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3       # k_sum += u_y^2

    # u_z
    vmovsd  24(%rsp), %xmm2           # U_3
    vdivsd  %xmm0, %xmm2, %xmm2       # u_z
    vmovsd  %xmm2, 24(%rdx)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3       # k_sum += u_z^2

    # k_plus = 0.5 * k_sum
    vmulsd  %xmm10, %xmm3, %xmm3      # k_plus in xmm3

    # q_plus = max(e_min, E_tilde / rho_plus)
    vmovsd  32(%rsp), %xmm2           # U_4 (E_tilde)
    vdivsd  %xmm0, %xmm2, %xmm2       # q_tilde
    vmaxsd  %xmm6, %xmm2, %xmm2       # q_plus
    vmovsd  %xmm2, 32(%rdx)           # store q_plus

    # e_plus = max(e_min, q_plus - k_plus)
    vsubsd  %xmm3, %xmm2, %xmm2       # q_plus - k_plus
    vmaxsd  %xmm6, %xmm2, %xmm2       # e_plus
    vmovsd  %xmm2, 40(%rdx)           # store e_plus

    # Advance pointers to next cell
    add     $48, %rsi                 # s0 += 6*8
    add     $48, %rdx                 # s  += 6*8
    add     $40, %rcx                 # flux_i += 5*8
    add     $40, %r8                  # flux_ip1 += 5*8
    dec     %rdi
    jnz     .Lloop

.Ldone:
    add     $48, %rsp                 # restore stack
    ret
.size spark_rkupdate, .-spark_rkupdate
