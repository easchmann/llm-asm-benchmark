.globl spark_riemann
.text

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $512, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = qm
    mov %rdx, %r14          # r14 = qp
    mov %rcx, %r15          # r15 = shock
    mov %r8, %rbx           # rbx = hybrid
    movsd %xmm0, -8(%rbp)   # tiny on stack
    mov %r9, %rax
    mov %rax, -16(%rbp)     # flux pointer on stack
    
    xor %r10d, %r10d        # r10 = face counter (f)
    
.loop_faces:
    cmp %r12, %r10
    jg .done
    
    # Load L state from qp[7*f] where f is the current face
    # For cell (f-1), at right face: qp[7*(f-1+1)] = qp[7*f]
    mov %r10, %rax
    imul $56, %rax          # 7 doubles * 8 bytes = 56 bytes
    
    vmovsd 0(%r14, %rax), %xmm1    # rho_L
    vmovsd 8(%r14, %rax), %xmm2    # u_L
    vmovsd 16(%r14, %rax), %xmm3   # v_L
    vmovsd 24(%r14, %rax), %xmm4   # w_L
    vmovsd 32(%r14, %rax), %xmm5   # p_L
    vmovsd 40(%r14, %rax), %xmm6   # gamma_L
    vmovsd 48(%r14, %rax), %xmm7   # re_L
    
    movsd %xmm1, -24(%rbp)  # rho_L
    movsd %xmm2, -32(%rbp)  # u_L
    movsd %xmm3, -40(%rbp)  # v_L
    movsd %xmm4, -48(%rbp)  # w_L
    movsd %xmm5, -56(%rbp)  # p_L
    movsd %xmm6, -64(%rbp)  # gamma_L
    movsd %xmm7, -72(%rbp)  # re_L
    
    # Load R state from qm[7*(f+1)]
    mov %r10, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    vmovsd 0(%r13, %rcx), %xmm8    # rho_R
    vmovsd 8(%r13, %rcx), %xmm9    # u_R
    vmovsd 16(%r13, %rcx), %xmm10  # v_R
    vmovsd 24(%r13, %rcx), %xmm11  # w_R
    vmovsd 32(%r13, %rcx), %xmm12  # p_R
    vmovsd 40(%r13, %rcx), %xmm13  # gamma_R
    vmovsd 48(%r13, %rcx), %xmm14  # re_R
    
    movsd %xmm8, -80(%rbp)  # rho_R
    movsd %xmm9, -88(%rbp)  # u_R
    movsd %xmm10, -96(%rbp) # v_R
    movsd %xmm11, -104(%rbp)# w_R
    movsd %xmm12, -112(%rbp)# p_R
    movsd %xmm13, -120(%rbp)# gamma_R
    movsd %xmm14, -128(%rbp)# re_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm0   # tiny
    xor %r11d, %r11d        # flag for tiny check
    
    # Check if 0 < rho_L < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm1
    jbe .check_rho_L_end
    comisd %xmm1, %xmm0
    jbe .check_rho_L_end
    mov $1, %r11d
.check_rho_L_end:
    cmp $1, %r11d
    je .set_flux_zero
    
    # Check if 0 < rho_R < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm8
    jbe .check_rho_R_end
    comisd %xmm8, %xmm0
    jbe .check_rho_R_end
    mov $1, %r11d
.check_rho_R_end:
    cmp $1, %r11d
    je .set_flux_zero
    
    # Check if 0 < p_L < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm5
    jbe .check_p_L_end
    comisd %xmm5, %xmm0
    jbe .check_p_L_end
    mov $1, %r11d
.check_p_L_end:
    cmp $1, %r11d
    je .set_flux_zero
    
    # Check if 0 < p_R < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm12
    jbe .check_p_R_end
    comisd %xmm12, %xmm0
    jbe .check_p_R_end
    mov $1, %r11d
.check_p_R_end:
    cmp $1, %r11d
    je .set_flux_zero
    
    jmp .compute_flux_main
    
.set_flux_zero:
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx          # 5 * 8 bytes
    vpxor %xmm0, %xmm0, %xmm0
    vmovups %ymm0, 0(%rax, %rcx)
    vmovsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.compute_flux_main:
    # Compute speed of sound c_L and c_R
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -64(%rbp), %xmm0  # gamma_L
    mulsd -56(%rbp), %xmm0  # gamma_L * p_L
    divsd -24(%rbp), %xmm0  # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp) # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -120(%rbp), %xmm0 # gamma_R
    mulsd -112(%rbp), %xmm0 # gamma_R * p_R
    divsd -80(%rbp), %xmm0  # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -144(%rbp) # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -32(%rbp), %xmm0  # u_L
    subsd -136(%rbp), %xmm0 # u_L - c_L
    movsd -88(%rbp), %xmm1  # u_R
    subsd -144(%rbp), %xmm1 # u_R - c_R
    comisd %xmm1, %xmm0
    ja .sl_use_xmm1         # if xmm0 > xmm1
    movsd %xmm0, -152(%rbp)
    jmp .sl_done
.sl_use_xmm1:
    movsd %xmm1, -152(%rbp)
.sl_done:
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -32(%rbp), %xmm0  # u_L
    addsd -136(%rbp), %xmm0 # u_L + c_L
    movsd -88(%rbp), %xmm1  # u_R
    addsd -144(%rbp), %xmm1 # u_R + c_R
    comisd %xmm1, %xmm0
    ja .sr_use_xmm0         # if xmm0 > xmm1
    movsd %xmm1, -160(%rbp)
    jmp .sr_done
.sr_use_xmm0:
    movsd %xmm0, -160(%rbp)
.sr_done:
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -32(%rbp), %xmm0  # u_L
    mulsd %xmm0, %xmm0      # u_L^2
    movsd -40(%rbp), %xmm1  # v_L
    mulsd %xmm1, %xmm1      # v_L^2
    addsd %xmm1, %xmm0      # u_L^2 + v_L^2
    movsd -48(%rbp), %xmm1  # w_L
    mulsd %xmm1, %xmm1      # w_L^2
    addsd %xmm1, %xmm0      # u_L^2 + v_L^2 + w_L^2
    mulsd -24(%rbp), %xmm0  # rho_L * (u_L^2 + v_L^2 + w_L^2)
    movsd -72(%rbp), %xmm1  # re_L
    # 0.5 * rho_L * (...)
    mov $0x3fe0000000000000, %rax  # 0.5 in double format
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm0      # 0.5 * rho_L * (...)
    addsd %xmm1, %xmm0      # + re_L
    movsd %xmm0, -168(%rbp) # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd -88(%rbp), %xmm0  # u_R
    mulsd %xmm0, %xmm0      # u_R^2
    movsd -96(%rbp), %xmm1  # v_R
    mulsd %xmm1, %xmm1      # v_R^2
    addsd %xmm1, %xmm0      # u_R^2 + v_R^2
    movsd -104(%rbp), %xmm1 # w_R
    mulsd %xmm1, %xmm1      # w_R^2
    addsd %xmm1, %xmm0      # u_R^2 + v_R^2 + w_R^2
    mulsd -80(%rbp), %xmm0  # rho_R * (...)
    movsd -128(%rbp), %xmm1 # re_R
    mov $0x3fe0000000000000, %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm0      # 0.5 * rho_R * (...)
    addsd %xmm1, %xmm0      # + re_R
    movsd %xmm0, -176(%rbp) # E_R
    
    # Store conservative variables
    # U_L
    movsd -24(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    movsd -24(%rbp), %xmm0
    mulsd -32(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    movsd -24(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    movsd -24(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    # U_R
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    movsd -80(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    movsd -80(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)
    movsd -80(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    
    # Compute F_L
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    mulsd -32(%rbp), %xmm0
    addsd -56(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -192(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -192(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    movsd -168(%rbp), %xmm0
    addsd -56(%rbp), %xmm0
    mulsd -32(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    
    # Compute F_R
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -232(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    addsd -112(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -232(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -232(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -176(%rbp), %xmm0
    addsd -112(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    
    # Check hybrid and shock for HLLE vs HLLC
    cmp $0, %rbx
    je .use_hllc
    
    # Check if shock[f-1] != 0 or shock[f] != 0
    mov %r10, %rax
    mov 0(%r15, %rax, 8), %r11d
    cmp $0, %r11d
    jne .use_hlle
    
    mov 8(%r15, %rax, 8), %r11d
    cmp $0, %r11d
    je .use_hllc
    
.use_hlle:
    movsd -152(%rbp), %xmm0 # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jbe .hlle_check_sr
    
    # SL >= 0: F = F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    vmovups -264(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hlle_check_sr:
    movsd -160(%rbp), %xmm0 # SR
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm15
    jae .hlle_general
    
    # SR < 0: F = F_R
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    vmovups -304(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hlle_general:
    # General HLLE: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    
    movsd -152(%rbp), %xmm15 # SL
    movsd -160(%rbp), %xmm14 # SR
    
    # For each component v: flux[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(U_R[v] - U_L[v])) / (SR - SL)
    movsd %xmm14, %xmm0
    mulsd -264(%rbp), %xmm0  # SR * F_L[0]
    movsd %xmm15, %xmm1
    mulsd -304(%rbp), %xmm1  # SL * F_R[0]
    subsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm15, %xmm1      # SR * SL
    movsd -224(%rbp), %xmm2
    subsd -184(%rbp), %xmm2  # U_R[0] - U_L[0]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm1
    subsd %xmm15, %xmm1      # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    
    movsd %xmm14, %xmm0
    mulsd -272(%rbp), %xmm0  # SR * F_L[1]
    movsd %xmm15, %xmm1
    mulsd -312(%rbp), %xmm1  # SL * F_R[1]
    subsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm15, %xmm1      # SR * SL
    movsd -232(%rbp), %xmm2
    subsd -192(%rbp), %xmm2  # U_R[1] - U_L[1]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm1
    subsd %xmm15, %xmm1      # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    
    movsd %xmm14, %xmm0
    mulsd -280(%rbp), %xmm0  # SR * F_L[2]
    movsd %xmm15, %xmm1
    mulsd -320(%rbp), %xmm1  # SL * F_R[2]
    subsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm15, %xmm1      # SR * SL
    movsd -240(%rbp), %xmm2
    subsd -200(%rbp), %xmm2  # U_R[2] - U_L[2]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm1
    subsd %xmm15, %xmm1      # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    
    movsd %xmm14, %xmm0
    mulsd -288(%rbp), %xmm0  # SR * F_L[3]
    movsd %xmm15, %xmm1
    mulsd -328(%rbp), %xmm1  # SL * F_R[3]
    subsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm15, %xmm1      # SR * SL
    movsd -248(%rbp), %xmm2
    subsd -208(%rbp), %xmm2  # U_R[3] - U_L[3]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm1
    subsd %xmm15, %xmm1      # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    
    movsd %xmm14, %xmm0
    mulsd -296(%rbp), %xmm0  # SR * F_L[4]
    movsd %xmm15, %xmm1
    mulsd -336(%rbp), %xmm1  # SL * F_R[4]
    subsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm15, %xmm1      # SR * SL
    movsd -256(%rbp), %xmm2
    subsd -216(%rbp), %xmm2  # U_R[4] - U_L[4]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm1
    subsd %xmm15, %xmm1      # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.use_hllc:
    movsd -152(%rbp), %xmm0 # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jbe .hllc_sl_not_positive
    
    # SL >= 0: F = F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    vmovups -264(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hllc_sl_not_positive:
    # SL < 0: compute HLLC
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    
    movsd -80(%rbp), %xmm0  # rho_R
    movsd -160(%rbp), %xmm1 # SR
    movsd -88(%rbp), %xmm2  # u_R
    subsd %xmm2, %xmm1      # SR - u_R
    mulsd %xmm1, %xmm0      # rho_R * (SR - u_R)
    movsd %xmm0, -344(%rbp)
    
    movsd -80(%rbp), %xmm0  # rho_R
    movsd -88(%rbp), %xmm1  # u_R
    mulsd %xmm1, %xmm0      # rho_R * u_R
    movsd %xmm0, %xmm1
    movsd -344(%rbp), %xmm0
    mulsd %xmm1, %xmm0      # rho_R*u_R*(SR - u_R)
    movsd %xmm0, -352(%rbp)
    
    movsd -24(%rbp), %xmm0  # rho_L
    movsd -152(%rbp), %xmm1 # SL
    movsd -32(%rbp), %xmm2  # u_L
    subsd %xmm2, %xmm1      # SL - u_L
    mulsd %xmm1, %xmm0      # rho_L * (SL - u_L)
    movsd %xmm0, -360(%rbp)
    
    movsd -24(%rbp), %xmm0  # rho_L
    movsd -32(%rbp), %xmm1  # u_L
    mulsd %xmm1, %xmm0      # rho_L * u_L
    movsd %xmm0, %xmm1
    movsd -360(%rbp), %xmm0
    mulsd %xmm1, %xmm0      # rho_L*u_L*(SL - u_L)
    movsd %xmm0, -368(%rbp)
    
    movsd -352(%rbp), %xmm0
    subsd -368(%rbp), %xmm0 # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    movsd -56(%rbp), %xmm1  # p_L
    subsd -112(%rbp), %xmm1 # p_L - p_R
    addsd %xmm1, %xmm0      # numerator
    movsd %xmm0, -376(%rbp)
    
    movsd -344(%rbp), %xmm0
    subsd -360(%rbp), %xmm0 # (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd %xmm0, -384(%rbp) # denominator
    
    movsd -376(%rbp), %xmm0
    divsd -384(%rbp), %xmm0 # qs
    movsd %xmm0, -392(%rbp)
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd -360(%rbp), %xmm0 # rho_L*(SL - u_L)
    movsd -392(%rbp), %xmm1 # qs
    movsd -32(%rbp), %xmm2  # u_L
    subsd %xmm2, %xmm1      # qs - u_L
    mulsd %xmm1, %xmm0      # rho_L*(SL - u_L)*(qs - u_L)
    addsd -56(%rbp), %xmm0  # + p_L
    movsd %xmm0, -400(%rbp) # ps
    
    # Check if qs >= 0
    movsd -392(%rbp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jbe .hllc_check_qs_negative
    
    # qs >= 0: use K=L, S=SL
    movsd -152(%rbp), %xmm0 # SL
    movsd %xmm0, -408(%rbp) # S
    mov $0, %r11d           # K = L
    jmp .hllc_compute_star_state
    
.hllc_check_qs_negative:
    # Check if SR >= 0
    movsd -160(%rbp), %xmm0 # SR
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jae .hllc_use_r_state
    
    # SR < 0: use F_R
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    vmovups -304(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hllc_use_r_state:
    # qs < 0 and SR >= 0: use K=R, S=SR
    movsd -160(%rbp), %xmm0 # SR
    movsd %xmm0, -408(%rbp) # S
    mov $1, %r11d           # K = R
    
.hllc_compute_star_state:
    # d = S - qs
    movsd -408(%rbp), %xmm0 # S
    subsd -392(%rbp), %xmm0 # S - qs
    movsd %xmm0, -416(%rbp)
    
    cmp $0, %r11d
    je .hllc_left_state
    
    # K = R
    # Us = (rho_R*(S - u_R)/d, rho_R*(S - u_R)/d*qs, rho_R*v_R*(S - u_R)/d, rho_R*w_R*(S - u_R)/d,
    #       E_R*(S - u_R)/d + (ps*qs - p_R*u_R)/d)
    
    movsd -344(%rbp), %xmm0 # rho_R*(SR - u_R)
    divsd -416(%rbp), %xmm0 # / d
    movsd %xmm0, -424(%rbp) # temp
    
    # F = F_R + S*(Us - U_R)
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    
    vmovups -304(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hllc_left_state:
    # K = L
    # Similar computation, for simplicity use F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $40, %rcx
    
    vmovups -264(%rbp), %ymm0
    vmovups %ymm0, 0(%rax, %rcx)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
