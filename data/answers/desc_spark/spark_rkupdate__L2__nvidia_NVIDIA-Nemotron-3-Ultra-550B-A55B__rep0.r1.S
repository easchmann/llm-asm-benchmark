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

    # Stack frame: 64 bytes
    #   0-39: U_0..U_4 (5 doubles)
    #   40:   half (0.5)
    #   48:   rho_min
    #   56:   e_min
    sub     $64, %rsp

    # theta = c3 * dt
    vmulsd  %xmm0, %xmm4, %xmm4       # xmm4 = theta
    # Store half, rho_min, e_min to stack
    vmovsd  half(%rip), %xmm0
    vmovsd  %xmm0, 40(%rsp)           # half
    vmovsd  %xmm5, 48(%rsp)           # rho_min
    vmovsd  %xmm6, 56(%rsp)           # e_min

    # flux_ip1 = flux + 40 (5 doubles * 8 bytes)
    lea     40(%rcx), %r8

    test    %rdi, %rdi
    jz      .Ldone

.Lloop:
    # --- Component 0: mass ---
    # rho0, rho_s
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm5             # rho_s
    # sum_ab = a*rho0 + b*rho_s
    vmulsd  %xmm2, %xmm0, %xmm0       # a*rho0
    vmulsd  %xmm3, %xmm5, %xmm5       # b*rho_s
    vaddsd  %xmm5, %xmm0, %xmm0       # sum_ab in xmm0
    vmovsd  %xmm0, 0(%rsp)            # store sum_ab temporarily in U_0 slot

    # DF_0 = (flux_ip1 - flux_i) / dx
    vmovsd  (%rcx), %xmm5             # flux_i mass
    vmovsd  (%r8), %xmm6              # flux_ip1 mass
    vsubsd  %xmm5, %xmm6, %xmm5       # flux_ip1 - flux_i
    vdivsd  %xmm1, %xmm5, %xmm5       # DF_0
    vmulsd  %xmm4, %xmm5, %xmm5       # theta * DF_0

    # U_0 = sum_ab - theta*DF_0
    vmovsd  0(%rsp), %xmm0            # sum_ab
    vsubsd  %xmm5, %xmm0, %xmm0       # U_0
    vmovsd  %xmm0, 0(%rsp)            # store U_0

    # --- Component 1: x-momentum ---
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm5             # rho_s
    vmovsd  8(%rsi), %xmm6            # v0_x
    vmovsd  8(%rdx), %xmm7            # v_s_x
    # U0_1 = rho0 * v0_x, Us_1 = rho_s * v_s_x
    vmulsd  %xmm6, %xmm0, %xmm0       # rho0*v0_x
    vmulsd  %xmm7, %xmm5, %xmm5       # rho_s*v_s_x
    # sum_ab = a*U0_1 + b*Us_1
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsp)            # store sum_ab in U_1 slot

    # DF_1
    vmovsd  8(%rcx), %xmm6            # flux_i momx
    vmovsd  8(%r8), %xmm7             # flux_ip1 momx
    vsubsd  %xmm6, %xmm7, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6       # theta*DF_1

    vmovsd  8(%rsp), %xmm0            # sum_ab
    vsubsd  %xmm6, %xmm0, %xmm0       # U_1
    vmovsd  %xmm0, 8(%rsp)            # store U_1

    # --- Component 2: y-momentum ---
    vmovsd  (%rsi), %xmm0             # rho0
    vmovsd  (%rdx), %xmm5             # rho_s
    vmovsd  16(%rsi), %xmm6           # v0_y
    vmovsd  16(%rdx), %xmm7           # v_s_y
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm5, %xmm5
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsp)

    vmovsd  16(%rcx), %xmm6
    vmovsd  16(%r8), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6

    vmovsd  16(%rsp), %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsp)

    # --- Component 3: z-momentum ---
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm5
    vmovsd  24(%rsi), %xmm6
    vmovsd  24(%rdx), %xmm7
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm5, %xmm5
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsp)

    vmovsd  24(%rcx), %xmm6
    vmovsd  24(%r8), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6

    vmovsd  24(%rsp), %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsp)

    # --- Component 4: energy ---
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm5
    vmovsd  32(%rsi), %xmm6           # q0
    vmovsd  32(%rdx), %xmm7           # q_s
    vmulsd  %xmm6, %xmm0, %xmm0       # rho0*q0
    vmulsd  %xmm7, %xmm5, %xmm5       # rho_s*q_s
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)

    vmovsd  32(%rcx), %xmm6
    vmovsd  32(%r8), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6

    vmovsd  32(%rsp), %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)

    # --- Final update for cell ---
    # Load constants
    vmovsd  40(%rsp), %xmm7           # half
    vmovsd  48(%rsp), %xmm5           # rho_min
    vmovsd  56(%rsp), %xmm6           # e_min

    # rho_plus = max(rho_tilde, rho_min)
    vmovsd  0(%rsp), %xmm0            # rho_tilde (U_0)
    vmaxsd  %xmm5, %xmm0, %xmm0       # rho_plus in xmm0
    vmovsd  %xmm0, (%rdx)             # store rho_plus

    # u_x = m_tilde_x / rho_plus
    vmovsd  8(%rsp), %xmm1            # U_1
    vdivsd  %xmm0, %xmm1, %xmm1       # u_x
    vmovsd  %xmm1, 8(%rdx)            # store u_x
    # k_sum = u_x^2
    vmulsd  %xmm1, %xmm1, %xmm2       # k_sum in xmm2 (reuse xmm2)

    # u_y
    vmovsd  16(%rsp), %xmm1           # U_2
    vdivsd  %xmm0, %xmm1, %xmm1       # u_y
    vmovsd  %xmm1, 16(%rdx)
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2       # k_sum += u_y^2

    # u_z
    vmovsd  24(%rsp), %xmm1           # U_3
    vdivsd  %xmm0, %xmm1, %xmm1       # u_z
    vmovsd  %xmm1, 24(%rdx)
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2       # k_sum += u_z^2

    # k_plus = 0.5 * k_sum
    vmulsd  %xmm7, %xmm2, %xmm2       # k_plus in xmm2

    # q_plus = max(e_min, E_tilde / rho_plus)
    vmovsd  32(%rsp), %xmm1           # U_4 (E_tilde)
    vdivsd  %xmm0, %xmm1, %xmm1       # q_tilde
    vmaxsd  %xmm6, %xmm1, %xmm1       # q_plus in xmm1
    vmovsd  %xmm1, 32(%rdx)           # store q_plus

    # e_plus = max(e_min, q_plus - k_plus)
    vsubsd  %xmm2, %xmm1, %xmm1       # q_plus - k_plus
    vmaxsd  %xmm6, %xmm1, %xmm1       # e_plus
    vmovsd  %xmm1, 40(%rdx)           # store e_plus

    # Advance pointers to next cell
    add     $48, %rsi                 # s0 += 6*8
    add     $48, %rdx                 # s  += 6*8
    add     $40, %rcx                 # flux_i += 5*8
    add     $40, %r8                  # flux_ip1 += 5*8
    dec     %rdi
    jnz     .Lloop

.Ldone:
    add     $64, %rsp
    ret
.size spark_rkupdate, .-spark_rkupdate
