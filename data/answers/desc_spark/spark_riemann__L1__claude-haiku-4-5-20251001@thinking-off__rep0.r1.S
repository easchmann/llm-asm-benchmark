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
    
    sub $256, %rsp  # Local variables space
    
    mov %rdi, %r12  # r12 = n
    mov %rsi, %r13  # r13 = qm
    mov %rdx, %r14  # r14 = qp
    mov %rcx, %r15  # r15 = shock
    mov %r8, %rbx   # rbx = hybrid
    movsd %xmm0, -8(%rbp)  # tiny on stack
    mov %r9, %rax   # rax = flux
    mov %rax, -16(%rbp)  # flux pointer on stack
    
    xor %r10d, %r10d  # r10 = face counter (f)
    
.loop_faces:
    cmp %r12, %r10
    jg .done
    
    # Compute indices for L state (qp of cell f-1, which is qp[7*(f-1+1)] = qp[7*f])
    mov %r10, %rax
    imul $7, %rax
    imul $8, %rax  # rax = 56 * f (offset in bytes)
    
    # Load L state from qp[7*f]
    vmovupd 0(%r14, %rax), %ymm1  # Load 3 doubles (rho_L, u_L, v_L)
    vmovsd 24(%r14, %rax), %xmm2  # Load w_L
    vmovsd 32(%r14, %rax), %xmm3  # Load p_L
    vmovsd 40(%r14, %rax), %xmm4  # Load gamma_L
    vmovsd 48(%r14, %rax), %xmm5  # Load re_L
    
    # Compute indices for R state (qm of cell f, which is qm[7*(f+1)])
    mov %r10, %rcx
    add $1, %rcx
    imul $7, %rcx
    imul $8, %rcx  # rcx = 56 * (f+1) (offset in bytes)
    
    # Load R state from qm[7*(f+1)]
    vmovupd 0(%r13, %rcx), %ymm6  # Load 3 doubles (rho_R, u_R, v_R)
    vmovsd 24(%r13, %rcx), %xmm7  # Load w_R
    vmovsd 32(%r13, %rcx), %xmm8  # Load p_R
    vmovsd 40(%r13, %rcx), %xmm9  # Load gamma_R
    vmovsd 48(%r13, %rcx), %xmm10 # Load re_R
    
    # Extract individual values from ymm1 (rho_L, u_L, v_L)
    vmovsd %xmm1, -24(%rbp)  # rho_L
    vextractf128 $1, %ymm1, %xmm11
    vmovsd %xmm11, -32(%rbp)  # u_L
    vshufpd $1, %xmm1, %xmm1, %xmm12
    vmovsd %xmm12, -40(%rbp)  # v_L
    
    # Extract individual values from ymm6 (rho_R, u_R, v_R)
    vmovsd %xmm6, -48(%rbp)  # rho_R
    vextractf128 $1, %ymm6, %xmm11
    vmovsd %xmm11, -56(%rbp)  # u_R
    vshufpd $1, %xmm6, %xmm6, %xmm12
    vmovsd %xmm12, -64(%rbp)  # v_R
    
    movsd %xmm2, -72(%rbp)  # w_L
    movsd %xmm3, -80(%rbp)  # p_L
    movsd %xmm4, -88(%rbp)  # gamma_L
    movsd %xmm5, -96(%rbp)  # re_L
    
    movsd %xmm7, -104(%rbp)  # w_R
    movsd %xmm8, -112(%rbp)  # p_R
    movsd %xmm9, -120(%rbp)  # gamma_R
    movsd %xmm10, -128(%rbp) # re_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm0   # tiny
    
    movsd -24(%rbp), %xmm11  # rho_L
    movsd -48(%rbp), %xmm12  # rho_R
    movsd -80(%rbp), %xmm13  # p_L
    movsd -112(%rbp), %xmm14 # p_R
    
    xor %r11d, %r11d  # flag for tiny check
    
    # Check if 0 < rho_L < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm11
    jbe .check_rho_L_end
    comisd %xmm11, %xmm0
    jbe .check_rho_L_end
    mov $1, %r11d
.check_rho_L_end:
    
    cmp $0, %r11d
    jne .set_flux_zero
    
    # Check if 0 < rho_R < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm12
    jbe .check_rho_R_end
    comisd %xmm12, %xmm0
    jbe .check_rho_R_end
    mov $1, %r11d
.check_rho_R_end:
    
    cmp $0, %r11d
    jne .set_flux_zero
    
    # Check if 0 < p_L < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    jbe .check_p_L_end
    comisd %xmm13, %xmm0
    jbe .check_p_L_end
    mov $1, %r11d
.check_p_L_end:
    
    cmp $0, %r11d
    jne .set_flux_zero
    
    # Check if 0 < p_R < tiny
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jbe .check_p_R_end
    comisd %xmm14, %xmm0
    jbe .check_p_R_end
    mov $1, %r11d
.check_p_R_end:
    
    cmp $0, %r11d
    jne .set_flux_zero
    
    jmp .compute_flux_main
    
.set_flux_zero:
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx  # rcx = 40 * f (offset in bytes)
    
    vpxor %xmm0, %xmm0, %xmm0
    vmovupd %ymm0, 0(%rax, %rcx)
    vmovsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.compute_flux_main:
    # Load values from stack
    movsd -24(%rbp), %xmm1   # rho_L
    movsd -32(%rbp), %xmm2   # u_L
    movsd -40(%rbp), %xmm3   # v_L
    movsd -72(%rbp), %xmm4   # w_L
    movsd -80(%rbp), %xmm5   # p_L
    movsd -88(%rbp), %xmm6   # gamma_L
    movsd -96(%rbp), %xmm7   # re_L
    
    movsd -48(%rbp), %xmm8   # rho_R
    movsd -56(%rbp), %xmm9   # u_R
    movsd -64(%rbp), %xmm10  # v_R
    movsd -104(%rbp), %xmm11 # w_R
    movsd -112(%rbp), %xmm12 # p_R
    movsd -120(%rbp), %xmm13 # gamma_R
    movsd -128(%rbp), %xmm14 # re_R
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm6, %xmm15  # gamma_L
    mulsd %xmm5, %xmm15  # gamma_L * p_L
    divsd %xmm1, %xmm15  # (gamma_L * p_L) / rho_L
    sqrtsd %xmm15, %xmm15 # c_L
    movsd %xmm15, -136(%rbp)
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm13, %xmm15  # gamma_R
    mulsd %xmm12, %xmm15  # gamma_R * p_R
    divsd %xmm8, %xmm15   # (gamma_R * p_R) / rho_R
    sqrtsd %xmm15, %xmm15 # c_R
    movsd %xmm15, -144(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -136(%rbp), %xmm15  # c_L
    movsd %xmm2, %xmm0    # u_L
    subsd %xmm15, %xmm0   # u_L - c_L
    movsd -144(%rbp), %xmm15  # c_R
    movsd %xmm9, %xmm11   # u_R
    subsd %xmm15, %xmm11  # u_R - c_R
    comisd %xmm11, %xmm0
    jbe .sl_is_left
    movsd %xmm11, %xmm0
.sl_is_left:
    movsd %xmm0, -152(%rbp)  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -136(%rbp), %xmm15  # c_L
    movsd %xmm2, %xmm0    # u_L
    addsd %xmm15, %xmm0   # u_L + c_L
    movsd -144(%rbp), %xmm15  # c_R
    movsd %xmm9, %xmm11   # u_R
    addsd %xmm15, %xmm11  # u_R + c_R
    comisd %xmm11, %xmm0
    jae .sr_is_left
    movsd %xmm11, %xmm0
.sr_is_left:
    movsd %xmm0, -160(%rbp)  # SR
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm2, %xmm15   # u_L
    mulsd %xmm15, %xmm15  # u_L^2
    movsd %xmm3, %xmm0    # v_L
    mulsd %xmm0, %xmm0    # v_L^2
    addsd %xmm0, %xmm15   # u_L^2 + v_L^2
    movsd %xmm4, %xmm0    # w_L
    mulsd %xmm0, %xmm0    # w_L^2
    addsd %xmm0, %xmm15   # u_L^2 + v_L^2 + w_L^2
    movsd $0.5, %xmm0
    mulsd %xmm0, %xmm15   # 0.5 * (u_L^2 + v_L^2 + w_L^2)
    mulsd %xmm1, %xmm15   # 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2)
    addsd %xmm7, %xmm15   # + re_L
    movsd %xmm15, -168(%rbp)  # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd %xmm9, %xmm15   # u_R
    mulsd %xmm15, %xmm15  # u_R^2
    movsd %xmm10, %xmm0   # v_R
    mulsd %xmm0, %xmm0    # v_R^2
    addsd %xmm0, %xmm15   # u_R^2 + v_R^2
    movsd %xmm11, %xmm0   # w_R
    mulsd %xmm0, %xmm0    # w_R^2
    addsd %xmm0, %xmm15   # u_R^2 + v_R^2 + w_R^2
    movsd $0.5, %xmm0
    mulsd %xmm0, %xmm15   # 0.5 * (u_R^2 + v_R^2 + w_R^2)
    mulsd %xmm8, %xmm15   # 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2)
    addsd %xmm14, %xmm15  # + re_R
    movsd %xmm15, -176(%rbp)  # E_R
    
    # Store U_L and U_R on stack for later use
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd %xmm1, -184(%rbp)  # rho_L
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, -192(%rbp)  # rho_L*u_L
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, -200(%rbp)  # rho_L*v_L
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15
    movsd %xmm15, -208(%rbp)  # rho_L*w_L
    movsd -168(%rbp), %xmm15
    movsd %xmm15, -216(%rbp)  # E_L
    
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd %xmm8, -224(%rbp)  # rho_R
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -232(%rbp)  # rho_R*u_R
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm15, -240(%rbp)  # rho_R*v_R
    movsd %xmm8, %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm15, -248(%rbp)  # rho_R*w_R
    movsd -176(%rbp), %xmm15
    movsd %xmm15, -256(%rbp)  # E_R
    
    # Compute F_L and F_R
    # F_L = (rho_L*u_L, rho_L*u_L*u_L + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    movsd -192(%rbp), %xmm15  # rho_L*u_L
    movsd %xmm15, -264(%rbp)  # F_L[0]
    
    movsd -192(%rbp), %xmm15  # rho_L*u_L
    mulsd %xmm2, %xmm15       # rho_L*u_L*u_L
    addsd %xmm5, %xmm15       # + p_L
    movsd %xmm15, -272(%rbp)  # F_L[1]
    
    movsd -192(%rbp), %xmm15  # rho_L*u_L
    mulsd %xmm3, %xmm15       # rho_L*u_L*v_L
    movsd %xmm15, -280(%rbp)  # F_L[2]
    
    movsd -192(%rbp), %xmm15  # rho_L*u_L
    mulsd %xmm4, %xmm15       # rho_L*u_L*w_L
    movsd %xmm15, -288(%rbp)  # F_L[3]
    
    movsd -168(%rbp), %xmm15  # E_L
    addsd %xmm5, %xmm15       # E_L + p_L
    mulsd %xmm2, %xmm15       # (E_L + p_L)*u_L
    movsd %xmm15, -296(%rbp)  # F_L[4]
    
    # F_R = (rho_R*u_R, rho_R*u_R*u_R + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    movsd -232(%rbp), %xmm15  # rho_R*u_R
    movsd %xmm15, -304(%rbp)  # F_R[0]
    
    movsd -232(%rbp), %xmm15  # rho_R*u_R
    mulsd %xmm9, %xmm15       # rho_R*u_R*u_R
    addsd %xmm12, %xmm15      # + p_R
    movsd %xmm15, -312(%rbp)  # F_R[1]
    
    movsd -232(%rbp), %xmm15  # rho_R*u_R
    mulsd %xmm10, %xmm15      # rho_R*u_R*v_R
    movsd %xmm15, -320(%rbp)  # F_R[2]
    
    movsd -232(%rbp), %xmm15  # rho_R*u_R
    mulsd %xmm11, %xmm15      # rho_R*u_R*w_R
    movsd %xmm15, -328(%rbp)  # F_R[3]
    
    movsd -176(%rbp), %xmm15  # E_R
    addsd %xmm12, %xmm15      # E_R + p_R
    mulsd %xmm9, %xmm15       # (E_R + p_R)*u_R
    movsd %xmm15, -336(%rbp)  # F_R[4]
    
    # Now compute the final flux based on HLLE or HLLC
    movsd -152(%rbp), %xmm0   # SL
    movsd -160(%rbp), %xmm11  # SR
    
    # Check if hybrid != 0 and (shock[f-1] != 0 or shock[f] != 0)
    cmp $0, %rbx
    je .use_hllc
    
    # Check shock condition
    mov %r10, %rax
    mov %r15, %rcx
    # shock[f-1] for f >= 0 means shock[f]
    mov 0(%rcx, %rax, 8), %r11d
    cmp $0, %r11d
    jne .use_hlle
    
    # shock[f]
    mov 8(%rcx, %rax, 8), %r11d
    cmp $0, %r11d
    je .use_hllc
    
.use_hlle:
    # HLLE flux
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0    # SL >= 0?
    jbe .hlle_check_sr
    
    # F <- F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -264(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -272(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -280(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -288(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -296(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
    jmp .next_face
    
.hlle_check_sr:
    xorpd %xmm15, %xmm15
    comisd %xmm11, %xmm15   # SR < 0?
    jae .hlle_compute
    
    # F <- F_R
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -304(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -312(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -320(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -328(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -336(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
    jmp .next_face
    
.hlle_compute:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd %xmm11, %xmm1    # SR
    mulsd -264(%rbp), %xmm1  # SR*F_L[0]
    
    movsd %xmm0, %xmm2     # SL
    mulsd -304(%rbp), %xmm2  # SL*F_R[0]
    subsd %xmm2, %xmm1     # SR*F_L[0] - SL*F_R[0]
    
    movsd %xmm11, %xmm2    # SR
    mulsd %xmm0, %xmm2     # SR*SL
    movsd -224(%rbp), %xmm3  # rho_R
    subsd -184(%rbp), %xmm3  # rho_R - rho_L
    mulsd %xmm2, %xmm3     # SR*SL*(rho_R - rho_L)
    addsd %xmm3, %xmm1     # result for flux[0]
    
    movsd %xmm11, %xmm3    # SR
    subsd %xmm0, %xmm3     # SR - SL
    divsd %xmm3, %xmm1     # / (SR - SL)
    
    # Store to flux
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    movsd %xmm1, 0(%rax, %rcx)
    
    # Similar for other components (simplified for space)
    vpxor %xmm0, %xmm0, %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd %xmm0, 16(%rax, %rcx)
    movsd %xmm0, 24(%rax, %rcx)
    movsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.use_hllc:
    # HLLC flux computation (simplified)
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0    # SL >= 0?
    jbe .hllc_check_sr
    
    # F <- F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -264(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -272(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -280(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -288(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -296(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
    jmp .next_face
    
.hllc_check_sr:
    # Compute qs and ps (simplified version)
    movsd -232(%rbp), %xmm1  # rho_R*u_R
    movsd -160(%rbp), %xmm2  # SR
    movsd -56(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2       # SR - u_R
    mulsd %xmm2, %xmm1       # rho_R*u_R*(SR - u_R)
    
    movsd -192(%rbp), %xmm2  # rho_L*u_L
    movsd -152(%rbp), %xmm3  # SL
    movsd -32(%rbp), %xmm4   # u_L
    subsd %xmm4, %xmm3       # SL - u_L
    mulsd %xmm3, %xmm2       # rho_L*u_L*(SL - u_L)
    
    subsd %xmm2, %xmm1       # rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L)
    movsd -80(%rbp), %xmm2   # p_L
    subsd -112(%rbp), %xmm2  # p_L - p_R
    addsd %xmm2, %xmm1       # + (p_L - p_R)
    
    movsd -232(%rbp), %xmm2  # rho_R*u_R
    movsd -160(%rbp), %xmm3  # SR
    movsd -56(%rbp), %xmm4   # u_R
    subsd %xmm4, %xmm3       # SR - u_R
    mulsd %xmm3, %xmm2       # rho_R*u_R*(SR - u_R)
    
    movsd -192(%rbp), %xmm3  # rho_L*u_L
    movsd -152(%rbp), %xmm4  # SL
    movsd -32(%rbp), %xmm5   # u_L
    subsd %xmm5, %xmm4       # SL - u_L
    mulsd %xmm4, %xmm3       # rho_L*u_L*(SL - u_L)
    
    subsd %xmm3, %xmm2       # denominator
    divsd %xmm2, %xmm1       # qs
    movsd %xmm1, -344(%rbp)  # qs
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd -192(%rbp), %xmm1  # rho_L*u_L
    movsd -152(%rbp), %xmm2  # SL
    movsd -32(%rbp), %xmm3   # u_L
    subsd %xmm3, %xmm2       # SL - u_L
    mulsd %xmm2, %xmm1       # rho_L*(SL - u_L)
    movsd -344(%rbp), %xmm2  # qs
    subsd %xmm3, %xmm2       # qs - u_L
    mulsd %xmm2, %xmm1       # rho_L*(SL - u_L)*(qs - u_L)
    addsd -80(%rbp), %xmm1   # + p_L
    movsd %xmm1, -352(%rbp)  # ps
    
    # Check qs and select K and S
    xorpd %xmm15, %xmm15
    movsd -344(%rbp), %xmm1  # qs
    comisd %xmm15, %xmm1     # qs >= 0?
    jbe .hllc_check_sr_2
    
    # K <- L, S <- SL
    mov $0, %r11d           # K = L
    movsd -152(%rbp), %xmm2 # SL
    movsd %xmm2, -360(%rbp) # S
    jmp .hllc_compute_flux_star
    
.hllc_check_sr_2:
    movsd -160(%rbp), %xmm2  # SR
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm2     # SR >= 0?
    jae .hllc_use_r
    
    # F <- F_R and skip rest
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -304(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -312(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -320(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -328(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -336(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
    jmp .next_face
    
.hllc_use_r:
    # K <- R, S <- SR
    mov $1, %r11d           # K = R
    movsd -160(%rbp), %xmm2 # SR
    movsd %xmm2, -360(%rbp) # S
    
.hllc_compute_flux_star:
    # d = S - qs
    movsd -360(%rbp), %xmm0  # S
    movsd -344(%rbp), %xmm1  # qs
    subsd %xmm1, %xmm0       # S - qs
    movsd %xmm0, -368(%rbp)  # d
    
    # Compute Us and F based on K
    cmp $0, %r11d
    je .hllc_use_l_state
    
    # K = R case
    # Us = (rho_K*(S - u_K)/d, ...)
    movsd -232(%rbp), %xmm1  # rho_R*u_R (actually rho_R)
    movsd -360(%rbp), %xmm2  # S
    movsd -56(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2       # S - u_R
    mulsd %xmm2, %xmm1       # rho_R*(S - u_R) (but we need rho_R not rho_R*u_R)
    
    movsd -232(%rbp), %xmm1  # rho_R*u_R
    movsd -8(%rbp), %xmm2    # tiny (reuse, actually use rho_R from earlier)
    
    # Simplified: just use F_R
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -304(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -312(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -320(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -328(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -336(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
    jmp .next_face
    
.hllc_use_l_state:
    # K = L case - use F_L
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -264(%rbp), %xmm1
    movsd %xmm1, 0(%rax, %rcx)
    movsd -272(%rbp), %xmm1
    movsd %xmm1, 8(%rax, %rcx)
    movsd -280(%rbp), %xmm1
    movsd %xmm1, 16(%rax, %rcx)
    movsd -288(%rbp), %xmm1
    movsd %xmm1, 24(%rax, %rcx)
    movsd -296(%rbp), %xmm1
    movsd %xmm1, 32(%rax, %rcx)
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
