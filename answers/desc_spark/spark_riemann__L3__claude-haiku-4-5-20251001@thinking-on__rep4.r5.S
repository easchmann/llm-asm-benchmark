.section .rodata
    .align 8
const_0_5:  .double 0.5

.text
.globl spark_riemann

spark_riemann:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = qm (left-face states)
    # %rdx = qp (right-face states)
    # %rcx = shock
    # %r8 = hybrid
    # %xmm0 = tiny
    # %r9 = flux

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $320, %rsp

    movsd %xmm0, 304(%rsp)  # save tiny
    movq %r9, %r10          # save flux pointer

    xorq %r11, %r11         # face counter

.loop_faces:
    cmpq %rdi, %r11
    jg .end_loop_faces

    # Load left state (qp[7*f + ...])
    movq %r11, %rax
    imulq $56, %rax
    leaq (%rdx,%rax), %r12

    movsd (%r12), %xmm0     # rho_L
    movsd 8(%r12), %xmm1    # u_L
    movsd 16(%r12), %xmm2   # v_L
    movsd 24(%r12), %xmm3   # w_L
    movsd 32(%r12), %xmm4   # p_L
    movsd 40(%r12), %xmm5   # gamma_L
    movsd 48(%r12), %xmm6   # e_L

    # Load right state (qm[7*(f+1) + ...])
    movq %r11, %rax
    addq $1, %rax
    imulq $56, %rax
    leaq (%rsi,%rax), %r12

    movsd (%r12), %xmm7     # rho_R
    movsd 8(%r12), %xmm8    # u_R
    movsd 16(%r12), %xmm9   # v_R
    movsd 24(%r12), %xmm10  # w_R
    movsd 32(%r12), %xmm11  # p_R
    movsd 40(%r12), %xmm12  # gamma_R
    movsd 48(%r12), %xmm13  # e_R

    # Check tiny values
    movsd 304(%rsp), %xmm14
    comisd %xmm14, %xmm0
    jb .zero_flux
    comisd %xmm14, %xmm7
    jb .zero_flux
    comisd %xmm14, %xmm4
    jb .zero_flux
    comisd %xmm14, %xmm11
    jb .zero_flux

    # Save all states to stack for later use
    movsd %xmm0, 0(%rsp)    # rho_L
    movsd %xmm1, 8(%rsp)    # u_L
    movsd %xmm2, 16(%rsp)   # v_L
    movsd %xmm3, 24(%rsp)   # w_L
    movsd %xmm4, 32(%rsp)   # p_L
    movsd %xmm5, 40(%rsp)   # gamma_L
    movsd %xmm6, 48(%rsp)   # e_L
    movsd %xmm7, 56(%rsp)   # rho_R
    movsd %xmm8, 64(%rsp)   # u_R
    movsd %xmm9, 72(%rsp)   # v_R
    movsd %xmm10, 80(%rsp)  # w_R
    movsd %xmm11, 88(%rsp)  # p_R
    movsd %xmm12, 96(%rsp)  # gamma_R
    movsd %xmm13, 104(%rsp) # e_R

    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 112(%rsp) # c_L

    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 120(%rsp) # c_R

    # Compute E_L = 0.5 * rho * (u^2 + v^2 + w^2) + e
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, 128(%rsp) # E_L

    # Compute E_R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 136(%rsp) # E_R

    # Compute wave speeds
    movsd 112(%rsp), %xmm14 # c_L
    movsd 120(%rsp), %xmm15 # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0
    subsd %xmm14, %xmm0      # xmm0 = u_L - c_L
    movsd 64(%rsp), %xmm1
    subsd %xmm15, %xmm1      # xmm1 = u_R - c_R
    comisd %xmm1, %xmm0      # compare xmm0 with xmm1
    jbe .sl_use_left         # if xmm0 <= xmm1
    movsd %xmm1, %xmm0       # else xmm0 = xmm1
.sl_use_left:
    movsd %xmm0, 144(%rsp)   # SL

    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0
    addsd %xmm14, %xmm0      # xmm0 = u_L + c_L
    movsd 64(%rsp), %xmm1
    addsd %xmm15, %xmm1      # xmm1 = u_R + c_R
    comisd %xmm1, %xmm0      # compare xmm0 with xmm1
    jae .sr_use_left         # if xmm0 >= xmm1
    movsd %xmm1, %xmm0       # else xmm0 = xmm1
.sr_use_left:
    movsd %xmm0, 152(%rsp)   # SR

    # Check HLLE vs HLLC
    movq %r8, %r13
    cmpq $0, %r13
    je .use_hllc

    # Check shock flags
    movq (%rcx,%r11,8), %r13
    orq 8(%rcx,%r11,8), %r13
    cmpq $0, %r13
    je .use_hllc

.use_hlle:
    movsd 144(%rsp), %xmm0  # SL
    movsd 152(%rsp), %xmm1  # SR
    xorpd %xmm14, %xmm14

    # Check if SL > 0
    comisd %xmm14, %xmm0
    ja .hlle_use_left

    # Check if SR < 0
    comisd %xmm1, %xmm14
    jb .hlle_use_right

    # Mixed case: SL <= 0 <= SR
    # Compute left physical flux
    movsd 0(%rsp), %xmm2    # rho_L
    movsd 8(%rsp), %xmm3    # u_L
    movsd 16(%rsp), %xmm4   # v_L
    movsd 24(%rsp), %xmm5   # w_L
    movsd 32(%rsp), %xmm6   # p_L
    movsd 128(%rsp), %xmm7  # E_L

    movsd %xmm3, %xmm8
    mulsd %xmm2, %xmm8      # rho_L * u_L
    movsd %xmm8, 160(%rsp)  # flux_L[0]

    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9      # rho_L*u_L^2 + p_L
    movsd %xmm9, 168(%rsp)  # flux_L[1]

    movsd %xmm8, %xmm9
    mulsd %xmm4, %xmm9
    movsd %xmm9, 176(%rsp)  # flux_L[2]

    movsd %xmm8, %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, 184(%rsp)  # flux_L[3]

    movsd %xmm7, %xmm9
    addsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 192(%rsp)  # flux_L[4]

    # Compute right physical flux
    movsd 56(%rsp), %xmm2   # rho_R
    movsd 64(%rsp), %xmm3   # u_R
    movsd 72(%rsp), %xmm4   # v_R
    movsd 80(%rsp), %xmm5   # w_R
    movsd 88(%rsp), %xmm6   # p_R
    movsd 136(%rsp), %xmm7  # E_R

    movsd %xmm3, %xmm8
    mulsd %xmm2, %xmm8      # rho_R * u_R
    movsd %xmm8, 200(%rsp)  # flux_R[0]

    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9      # rho_R*u_R^2 + p_R
    movsd %xmm9, 208(%rsp)  # flux_R[1]

    movsd %xmm8, %xmm9
    mulsd %xmm4, %xmm9
    movsd %xmm9, 216(%rsp)  # flux_R[2]

    movsd %xmm8, %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, 224(%rsp)  # flux_R[3]

    movsd %xmm7, %xmm9
    addsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 232(%rsp)  # flux_R[4]

    # Compute HLLE flux: (SR*flux_L - SL*flux_R + SR*SL*(cons_R - cons_L)) / (SR - SL)
    movsd 144(%rsp), %xmm0  # SL
    movsd 152(%rsp), %xmm1  # SR
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2      # SR - SL
    mulsd %xmm1, %xmm0      # SR * SL

    # flux[0]
    movsd 160(%rsp), %xmm3  # flux_L[0]
    movsd 200(%rsp), %xmm4  # flux_R[0]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # SR * flux_L[0]
    movsd 144(%rsp), %xmm6
    mulsd %xmm4, %xmm6      # SL * flux_R[0]
    subsd %xmm6, %xmm5      # SR*flux_L[0] - SL*flux_R[0]
    movsd 0(%rsp), %xmm6
    movsd 56(%rsp), %xmm7
    subsd %xmm6, %xmm7      # rho_R - rho_L
    mulsd %xmm0, %xmm7      # SR*SL*(rho_R - rho_L)
    addsd %xmm7, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 248(%rsp)  # final flux[0]

    # flux[1]
    movsd 168(%rsp), %xmm3  # flux_L[1]
    movsd 208(%rsp), %xmm4  # flux_R[1]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # SR * flux_L[1]
    movsd 144(%rsp), %xmm6
    mulsd %xmm4, %xmm6      # SL * flux_R[1]
    subsd %xmm6, %xmm5      # SR*flux_L[1] - SL*flux_R[1]
    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd %xmm6, %xmm7      # rho_L*u_L
    movsd 56(%rsp), %xmm6
    movsd 64(%rsp), %xmm8
    mulsd %xmm6, %xmm8      # rho_R*u_R
    subsd %xmm7, %xmm8      # rho_R*u_R - rho_L*u_L
    mulsd %xmm0, %xmm8      # SR*SL*(...)
    addsd %xmm8, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 256(%rsp)  # final flux[1]

    # flux[2]
    movsd 176(%rsp), %xmm3  # flux_L[2]
    movsd 216(%rsp), %xmm4  # flux_R[2]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # SR * flux_L[2]
    movsd 144(%rsp), %xmm6
    mulsd %xmm4, %xmm6      # SL * flux_R[2]
    subsd %xmm6, %xmm5      # SR*flux_L[2] - SL*flux_R[2]
    movsd 0(%rsp), %xmm6
    movsd 16(%rsp), %xmm7
    mulsd %xmm6, %xmm7      # rho_L*v_L
    movsd 56(%rsp), %xmm6
    movsd 72(%rsp), %xmm8
    mulsd %xmm6, %xmm8      # rho_R*v_R
    subsd %xmm7, %xmm8      # rho_R*v_R - rho_L*v_L
    mulsd %xmm0, %xmm8      # SR*SL*(...)
    addsd %xmm8, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 264(%rsp)  # final flux[2]

    # flux[3]
    movsd 184(%rsp), %xmm3  # flux_L[3]
    movsd 224(%rsp), %xmm4  # flux_R[3]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # SR * flux_L[3]
    movsd 144(%rsp), %xmm6
    mulsd %xmm4, %xmm6      # SL * flux_R[3]
    subsd %xmm6, %xmm5      # SR*flux_L[3] - SL*flux_R[3]
    movsd 0(%rsp), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd %xmm6, %xmm7      # rho_L*w_L
    movsd 56(%rsp), %xmm6
    movsd 80(%rsp), %xmm8
    mulsd %xmm6, %xmm8      # rho_R*w_R
    subsd %xmm7, %xmm8      # rho_R*w_R - rho_L*w_L
    mulsd %xmm0, %xmm8      # SR*SL*(...)
    addsd %xmm8, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 272(%rsp)  # final flux[3]

    # flux[4]
    movsd 192(%rsp), %xmm3  # flux_L[4]
    movsd 232(%rsp), %xmm4  # flux_R[4]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # SR * flux_L[4]
    movsd 144(%rsp), %xmm6
    mulsd %xmm4, %xmm6      # SL * flux_R[4]
    subsd %xmm6, %xmm5      # SR*flux_L[4] - SL*flux_R[4]
    movsd 136(%rsp), %xmm6
    movsd 128(%rsp), %xmm7
    subsd %xmm7, %xmm6      # E_R - E_L
    mulsd %xmm0, %xmm6      # SR*SL*(E_R - E_L)
    addsd %xmm6, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 280(%rsp)  # final flux[4]

    jmp .store_final_flux

.hlle_use_left:
    # Use left physical flux
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    jmp .store_final_flux

.hlle_use_right:
    # Use right physical flux
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    jmp .store_final_flux

.use_hllc:
    movsd 144(%rsp), %xmm0  # SL
    xorpd %xmm14, %xmm14

    comisd %xmm14, %xmm0
    jae .hllc_left_flux

    # Compute contact speed and pressure
    movsd 0(%rsp), %xmm2    # rho_L
    movsd 8(%rsp), %xmm3    # u_L
    movsd 32(%rsp), %xmm4   # p_L
    movsd 56(%rsp), %xmm5   # rho_R
    movsd 64(%rsp), %xmm6   # u_R
    movsd 88(%rsp), %xmm7   # p_R
    movsd 152(%rsp), %xmm8  # SR
    movsd 144(%rsp), %xmm14 # SL

    # qs numerator
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9      # SR - u_R
    movsd %xmm5, %xmm10
    mulsd %xmm9, %xmm10
    mulsd %xmm6, %xmm10     # rho_R * u_R * (SR - u_R)

    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9      # SL - u_L
    movsd %xmm2, %xmm11
    mulsd %xmm9, %xmm11
    mulsd %xmm3, %xmm11     # rho_L * u_L * (SL - u_L)

    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm7, %xmm12     # qs numerator

    # qs denominator
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9      # SR - u_R
    movsd %xmm5, %xmm13
    mulsd %xmm9, %xmm13     # rho_R * (SR - u_R)

    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9      # SL - u_L
    movsd %xmm2, %xmm15
    mulsd %xmm9, %xmm15     # rho_L * (SL - u_L)

    movsd %xmm13, %xmm11
    subsd %xmm15, %xmm11

    divsd %xmm11, %xmm12
    movsd %xmm12, 160(%rsp) # qs

    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9      # SL - u_L
    movsd %xmm12, %xmm10
    subsd %xmm3, %xmm10     # qs - u_L
    mulsd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 168(%rsp) # ps

    # Check qs sign
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm12
    jae .hllc_left_star

    # qs < 0, check SR
    movsd 152(%rsp), %xmm8  # SR
    comisd %xmm1, %xmm8
    jb .hllc_right_flux

.hllc_right_star:
    movsd 56(%rsp), %xmm0   # rho_R
    movsd 64(%rsp), %xmm1   # u_R
    movsd 72(%rsp), %xmm2   # v_R
    movsd 80(%rsp), %xmm3   # w_R
    movsd 88(%rsp), %xmm4   # p_R
    movsd 136(%rsp), %xmm5  # E_R
    movsd 160(%rsp), %xmm6  # qs
    movsd 168(%rsp), %xmm7  # ps
    movsd 152(%rsp), %xmm8  # SR

    # Compute r = (S - u) / (S - qs)
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9      # SR - qs
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10     # SR - u_R
    divsd %xmm9, %xmm10     # r

    # Compute right physical flux first
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11     # rho_R * u_R
    movsd %xmm11, 200(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 208(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 216(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 224(%rsp)

    movsd %xmm5, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 232(%rsp)

    # Compute star state rho*r
    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11    # rho_star = rho_R * r

    # Compute flux[0] = physical_flux[0] + SR * (rho_star - rho_R)
    movsd 200(%rsp), %xmm13 # physical flux[0]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_R
    mulsd %xmm8, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 248(%rsp)

    # Compute flux[1] = physical_flux[1] + SR * (rho_star*qs - rho_R*u_R)
    movsd 208(%rsp), %xmm13 # physical flux[1]
    movsd %xmm11, %xmm14
    mulsd %xmm6, %xmm14     # rho_star * qs
    movsd 200(%rsp), %xmm15
    subsd %xmm15, %xmm14    # rho_star*qs - rho_R*u_R
    mulsd %xmm8, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 256(%rsp)

    # Compute flux[2] = physical_flux[2] + SR * (rho_star*v_R - rho_R*v_R)
    movsd 216(%rsp), %xmm13 # physical flux[2]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_R
    mulsd %xmm2, %xmm14     # (rho_star - rho_R)*v_R
    mulsd %xmm8, %xmm14     # SR * (rho_star - rho_R)*v_R
    addsd %xmm13, %xmm14
    movsd %xmm14, 264(%rsp)

    # Compute flux[3] = physical_flux[3] + SR * (rho_star*w_R - rho_R*w_R)
    movsd 224(%rsp), %xmm13 # physical flux[3]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_R
    mulsd %xmm3, %xmm14     # (rho_star - rho_R)*w_R
    mulsd %xmm8, %xmm14     # SR * (rho_star - rho_R)*w_R
    addsd %xmm13, %xmm14
    movsd %xmm14, 272(%rsp)

    # Compute flux[4]
    movsd 232(%rsp), %xmm13 # physical flux[4]
    movsd %xmm7, %xmm14     # ps
    mulsd %xmm6, %xmm14     # ps*qs
    movsd %xmm4, %xmm15     # p_R
    mulsd %xmm1, %xmm15     # p_R*u_R
    subsd %xmm15, %xmm14    # ps*qs - p_R*u_R
    divsd %xmm9, %xmm14     # (ps*qs - p_R*u_R) / (SR - qs)
    movsd %xmm5, %xmm15     # E_R
    mulsd %xmm10, %xmm15    # E_R*r
    addsd %xmm14, %xmm15    # E_R*r + (ps*qs - p_R*u_R)/(SR-qs)
    movsd %xmm15, 176(%rsp) # save
    subsd %xmm5, %xmm15     # E_R*r + ... - E_R
    mulsd %xmm8, %xmm15     # SR * [...]
    addsd %xmm13, %xmm15
    movsd %xmm15, 280(%rsp)

    jmp .store_final_flux

.hllc_left_star:
    movsd 0(%rsp), %xmm0    # rho_L
    movsd 8(%rsp), %xmm1    # u_L
    movsd 16(%rsp), %xmm2   # v_L
    movsd 24(%rsp), %xmm3   # w_L
    movsd 32(%rsp), %xmm4   # p_L
    movsd 128(%rsp), %xmm5  # E_L
    movsd 160(%rsp), %xmm6  # qs
    movsd 168(%rsp), %xmm7  # ps
    movsd 144(%rsp), %xmm8  # SL

    # Compute r = (S - u) / (S - qs)
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9      # SL - qs
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10     # SL - u_L
    divsd %xmm9, %xmm10     # r

    # Compute left physical flux first
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11     # rho_L * u_L
    movsd %xmm11, 160(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 168(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 176(%rsp)

    movsd %xmm11, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 184(%rsp)

    movsd %xmm5, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 192(%rsp)

    # Compute star state rho*r
    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11    # rho_star = rho_L * r

    # Compute flux[0] = physical_flux[0] + SL * (rho_star - rho_L)
    movsd 160(%rsp), %xmm13 # physical flux[0]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_L
    mulsd %xmm8, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 248(%rsp)

    # Compute flux[1] = physical_flux[1] + SL * (rho_star*qs - rho_L*u_L)
    movsd 168(%rsp), %xmm13 # physical flux[1]
    movsd %xmm11, %xmm14
    mulsd %xmm6, %xmm14     # rho_star * qs
    movsd 160(%rsp), %xmm15
    subsd %xmm15, %xmm14    # rho_star*qs - rho_L*u_L
    mulsd %xmm8, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 256(%rsp)

    # Compute flux[2] = physical_flux[2] + SL * (rho_star*v_L - rho_L*v_L)
    movsd 176(%rsp), %xmm13 # physical flux[2]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_L
    mulsd %xmm2, %xmm14     # (rho_star - rho_L)*v_L
    mulsd %xmm8, %xmm14     # SL * (rho_star - rho_L)*v_L
    addsd %xmm13, %xmm14
    movsd %xmm14, 264(%rsp)

    # Compute flux[3] = physical_flux[3] + SL * (rho_star*w_L - rho_L*w_L)
    movsd 184(%rsp), %xmm13 # physical flux[3]
    movsd %xmm11, %xmm14
    subsd %xmm0, %xmm14     # rho_star - rho_L
    mulsd %xmm3, %xmm14     # (rho_star - rho_L)*w_L
    mulsd %xmm8, %xmm14     # SL * (rho_star - rho_L)*w_L
    addsd %xmm13, %xmm14
    movsd %xmm14, 272(%rsp)

    # Compute flux[4]
    movsd 192(%rsp), %xmm13 # physical flux[4]
    movsd %xmm7, %xmm14     # ps
    mulsd %xmm6, %xmm14     # ps*qs
    movsd %xmm4, %xmm15     # p_L
    mulsd %xmm1, %xmm15     # p_L*u_L
    subsd %xmm15, %xmm14    # ps*qs - p_L*u_L
    divsd %xmm9, %xmm14     # (ps*qs - p_L*u_L) / (SL - qs)
    movsd %xmm5, %xmm15     # E_L
    mulsd %xmm10, %xmm15    # E_L*r
    addsd %xmm14, %xmm15    # E_L*r + (ps*qs - p_L*u_L)/(SL-qs)
    movsd %xmm15, 176(%rsp) # save
    subsd %xmm5, %xmm15     # E_L*r + ... - E_L
    mulsd %xmm8, %xmm15     # SL * [...]
    addsd %xmm13, %xmm15
    movsd %xmm15, 280(%rsp)

    jmp .store_final_flux

.hllc_left_flux:
    movsd 0(%rsp), %xmm0    # rho_L
    movsd 8(%rsp), %xmm1    # u_L
    movsd 16(%rsp), %xmm2   # v_L
    movsd 24(%rsp), %xmm3   # w_L
    movsd 32(%rsp), %xmm4   # p_L
    movsd 128(%rsp), %xmm5  # E_L

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 248(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 256(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 264(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 272(%rsp)

    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 280(%rsp)

    jmp .store_final_flux

.hllc_right_flux:
    movsd 56(%rsp), %xmm0   # rho_R
    movsd 64(%rsp), %xmm1   # u_R
    movsd 72(%rsp), %xmm2   # v_R
    movsd 80(%rsp), %xmm3   # w_R
    movsd 88(%rsp), %xmm4   # p_R
    movsd 136(%rsp), %xmm5  # E_R

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 248(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 256(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 264(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 272(%rsp)

    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 280(%rsp)

.store_final_flux:
    movq %r11, %rax
    imulq $5, %rax
    leaq (%r10,%rax,8), %r12

    movsd 248(%rsp), %xmm0
    movsd 256(%rsp), %xmm1
    movsd 264(%rsp), %xmm2
    movsd 272(%rsp), %xmm3
    movsd 280(%rsp), %xmm4

    movsd %xmm0, (%r12)
    movsd %xmm1, 8(%r12)
    movsd %xmm2, 16(%r12)
    movsd %xmm3, 24(%r12)
    movsd %xmm4, 32(%r12)

    jmp .next_face

.zero_flux:
    movq %r11, %rax
    imulq $5, %rax
    leaq (%r10,%rax,8), %r12

    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r12)
    movsd %xmm0, 8(%r12)
    movsd %xmm0, 16(%r12)
    movsd %xmm0, 24(%r12)
    movsd %xmm0, 32(%r12)

.next_face:
    incq %r11
    jmp .loop_faces

.end_loop_faces:
    addq $320, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
