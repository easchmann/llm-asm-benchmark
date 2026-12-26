.section .text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $400, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    mov 16(%rbp), %r10       # r10 = flux pointer
    
    xor %r11, %r11           # r11 = f (face counter)
    
.loop_faces:
    cmp %r12, %r11
    jge .end_function
    
    # Calculate addresses for left and right states
    # Left state from qp at index f (actually qp[7*(f+1)+...])
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax           # 7*8 bytes per cell
    add %r14, %rax           # qp + 7*8*(f+1)
    mov %rax, -16(%rbp)      # save left state address
    
    # Right state from qm at index f+1
    mov %r11, %rdx
    add $1, %rdx
    imul $56, %rdx
    add %r13, %rdx
    mov %rdx, -24(%rbp)      # save right state address
    
    # Load left state
    mov -16(%rbp), %rax
    movsd (%rax), %xmm0      # rho_L
    movsd %xmm0, -32(%rbp)
    movsd 8(%rax), %xmm0     # u_L
    movsd %xmm0, -40(%rbp)
    movsd 16(%rax), %xmm0    # v_L
    movsd %xmm0, -48(%rbp)
    movsd 24(%rax), %xmm0    # w_L
    movsd %xmm0, -56(%rbp)
    movsd 32(%rax), %xmm0    # p_L
    movsd %xmm0, -64(%rbp)
    movsd 40(%rax), %xmm0    # gamma_L
    movsd %xmm0, -72(%rbp)
    movsd 48(%rax), %xmm0    # e_L
    movsd %xmm0, -80(%rbp)
    
    # Load right state
    mov -24(%rbp), %rdx
    movsd (%rdx), %xmm0      # rho_R
    movsd %xmm0, -88(%rbp)
    movsd 8(%rdx), %xmm0     # u_R
    movsd %xmm0, -96(%rbp)
    movsd 16(%rdx), %xmm0    # v_R
    movsd %xmm0, -104(%rbp)
    movsd 24(%rdx), %xmm0    # w_R
    movsd %xmm0, -112(%rbp)
    movsd 32(%rdx), %xmm0    # p_R
    movsd %xmm0, -120(%rbp)
    movsd 40(%rdx), %xmm0    # gamma_R
    movsd %xmm0, -128(%rbp)
    movsd 48(%rdx), %xmm0    # e_R
    movsd %xmm0, -136(%rbp)
    
    # Check tiny condition
    movsd -8(%rbp), %xmm1    # tiny
    xorpd %xmm0, %xmm0
    
    movsd -32(%rbp), %xmm2   # rho_L
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .rho_L_ok
    jmp .zero_flux
.rho_L_ok:
    
    movsd -88(%rbp), %xmm2   # rho_R
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .rho_R_ok
    jmp .zero_flux
.rho_R_ok:
    
    movsd -64(%rbp), %xmm2   # p_L
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .p_L_ok
    jmp .zero_flux
.p_L_ok:
    
    movsd -120(%rbp), %xmm2  # p_R
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .p_R_ok
    jmp .zero_flux
.p_R_ok:
    
    # Compute sound speeds c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -72(%rbp), %xmm0   # gamma_L
    mulsd -64(%rbp), %xmm0   # gamma_L * p_L
    divsd -32(%rbp), %xmm0   # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -144(%rbp)  # c_L
    
    # Compute sound speed c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -128(%rbp), %xmm0  # gamma_R
    mulsd -120(%rbp), %xmm0  # gamma_R * p_R
    divsd -88(%rbp), %xmm0   # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -152(%rbp)  # c_R
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + e_L
    movsd -40(%rbp), %xmm0   # u_L
    mulsd %xmm0, %xmm0       # u_L^2
    movsd -48(%rbp), %xmm1   # v_L
    mulsd %xmm1, %xmm1       # v_L^2
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1   # w_L
    mulsd %xmm1, %xmm1       # w_L^2
    addsd %xmm1, %xmm0       # u_L^2 + v_L^2 + w_L^2
    mulsd -32(%rbp), %xmm0   # rho_L * (...)
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0       # 0.5 * rho_L * (...)
    addsd -80(%rbp), %xmm0   # + e_L
    movsd %xmm0, -160(%rbp)  # E_L
    
    # Compute E_R
    movsd -96(%rbp), %xmm0   # u_R
    mulsd %xmm0, %xmm0
    movsd -104(%rbp), %xmm1  # v_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1  # w_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -88(%rbp), %xmm0
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0
    addsd -136(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)  # E_R
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd -40(%rbp), %xmm0   # u_L
    subsd -144(%rbp), %xmm0  # u_L - c_L
    movsd -96(%rbp), %xmm1   # u_R
    subsd -152(%rbp), %xmm1  # u_R - c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jbe .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, -176(%rbp)  # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd -40(%rbp), %xmm0   # u_L
    addsd -144(%rbp), %xmm0  # u_L + c_L
    movsd -96(%rbp), %xmm1   # u_R
    addsd -152(%rbp), %xmm1  # u_R + c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jae .sr_is_left
    movsd %xmm1, %xmm0
.sr_is_left:
    movsd %xmm0, -184(%rbp)  # SR
    
    # Compute conserved vectors
    # U_L[0] = rho_L
    movsd -32(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    
    # U_L[1] = rho_L * u_L
    movsd -32(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    
    # U_L[2] = rho_L * v_L
    movsd -32(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    
    # U_L[3] = rho_L * w_L
    movsd -32(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    # U_L[4] = E_L
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    # U_R[0] = rho_R
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    
    # U_R[1] = rho_R * u_R
    movsd -88(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)
    
    # U_R[2] = rho_R * v_R
    movsd -88(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    
    # U_R[3] = rho_R * w_R
    movsd -88(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    
    # U_R[4] = E_R
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    
    # Compute physical fluxes
    # flux_L[0] = rho_L * u_L
    movsd -32(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    
    # flux_L[1] = rho_L * u_L^2 + p_L
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    
    # flux_L[2] = rho_L * u_L * v_L
    movsd -32(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    
    # flux_L[3] = rho_L * u_L * w_L
    movsd -32(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    
    # flux_L[4] = (E_L + p_L) * u_L
    movsd -160(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    
    # flux_R[0] = rho_R * u_R
    movsd -88(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    
    # flux_R[1] = rho_R * u_R^2 + p_R
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    # flux_R[2] = rho_R * u_R * v_R
    movsd -88(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    
    # flux_R[3] = rho_R * u_R * w_R
    movsd -88(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    
    # flux_R[4] = (E_R + p_R) * u_R
    movsd -168(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    
    # Check hybrid flag and shock conditions
    test %rbx, %rbx
    jz .do_hllc_main
    
    # Check shock flags: shock[f] or shock[f-1]
    mov %r11, %rax
    mov (%r15, %rax, 8), %rcx
    test %rcx, %rcx
    jnz .do_hlle_main
    
    mov %r11, %rax
    test %rax, %rax
    jz .do_hllc_main
    dec %rax
    mov (%r15, %rax, 8), %rcx
    test %rcx, %rcx
    jz .do_hllc_main
    
.do_hlle_main:
    # HLLE solver
    movsd -176(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .hlle_use_right_flux
    
    movsd -184(%rbp), %xmm0  # SR
    comisd %xmm0, %xmm1
    jb .hlle_use_left_flux
    
    # HLLE: (SR * flux_L - SL * flux_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -184(%rbp), %xmm0  # SR
    mulsd -272(%rbp), %xmm0  # SR * flux_L[0]
    movsd -176(%rbp), %xmm1  # SL
    mulsd -312(%rbp), %xmm1  # SL * flux_R[0]
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -176(%rbp), %xmm1  # SR * SL
    movsd -232(%rbp), %xmm2  # U_R[0] (rho_R)
    subsd -192(%rbp), %xmm2  # U_R[0] - U_L[0]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -176(%rbp), %xmm1  # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)  # hlle_flux[0]
    
    movsd -184(%rbp), %xmm0
    mulsd -280(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -320(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -176(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    subsd -200(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd -184(%rbp), %xmm0
    mulsd -288(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -328(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -176(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    subsd -208(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
    movsd -184(%rbp), %xmm0
    mulsd -296(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -336(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -176(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    subsd -216(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)
    
    movsd -184(%rbp), %xmm0
    mulsd -304(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -344(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -176(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    subsd -224(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)
    
    jmp .store_flux_main
    
.hlle_use_left_flux:
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)
    jmp .store_flux_main
    
.hlle_use_right_flux:
    movsd -312(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)
    jmp .store_flux_main
    
.do_hllc_main:
    # HLLC solver
    movsd -176(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .hllc_use_left_flux
    
    # SL < 0: compute contact speed and pressure
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -184(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2       # SR - u_R
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3       # rho_R * u_R
    mulsd %xmm2, %xmm3       # rho_R * u_R * (SR - u_R)
    
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -176(%rbp), %xmm2  # SL
    subsd %xmm1, %xmm2       # SL - u_L
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4       # rho_L * u_L
    mulsd %xmm2, %xmm4       # rho_L * u_L * (SL - u_L)
    subsd %xmm4, %xmm3
    
    movsd -64(%rbp), %xmm0   # p_L
    subsd -120(%rbp), %xmm0  # p_L - p_R
    addsd %xmm0, %xmm3       # numerator for qs
    
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -184(%rbp), %xmm1  # SR
    movsd -96(%rbp), %xmm2   # u_R
    subsd %xmm2, %xmm1       # SR - u_R
    mulsd %xmm0, %xmm1       # rho_R * (SR - u_R)
    
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -176(%rbp), %xmm2  # SL
    movsd -40(%rbp), %xmm4   # u_L
    subsd %xmm4, %xmm2       # SL - u_L
    mulsd %xmm0, %xmm2       # rho_L * (SL - u_L)
    subsd %xmm2, %xmm1       # denominator
    
    divsd %xmm1, %xmm3       # qs
    movsd %xmm3, -392(%rbp)
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -176(%rbp), %xmm1  # SL
    movsd -40(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    mulsd %xmm0, %xmm1
    movsd -392(%rbp), %xmm0  # qs
    subsd %xmm2, %xmm0       # qs - u_L
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0   # + p_L
    movsd %xmm0, -400(%rbp)  # ps
    
    movsd -392(%rbp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .hllc_left_star
    
    movsd -184(%rbp), %xmm0  # SR
    comisd %xmm0, %xmm1
    jb .hllc_right_star
    
    # If SR >= 0 and qs < 0: use right star
.hllc_right_star:
    # r = (SR - u_R) / (SR - qs)
    movsd -184(%rbp), %xmm0  # SR
    movsd -96(%rbp), %xmm1   # u_R
    subsd %xmm1, %xmm0       # SR - u_R
    movsd -184(%rbp), %xmm1  # SR
    movsd -392(%rbp), %xmm2  # qs
    subsd %xmm2, %xmm1       # SR - qs
    divsd %xmm1, %xmm0       # r
    
    # U_star = (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs))
    movsd -88(%rbp), %xmm1   # rho_R
    mulsd %xmm0, %xmm1       # rho_R * r
    
    movsd -88(%rbp), %xmm2
    mulsd %xmm0, %xmm2       # rho_R * r
    movsd -392(%rbp), %xmm3  # qs
    mulsd %xmm3, %xmm2       # rho_R * r * qs
    
    movsd -88(%rbp), %xmm3
    movsd -104(%rbp), %xmm4  # v_R
    mulsd %xmm4, %xmm3       # rho_R * v_R
    mulsd %xmm0, %xmm3       # rho_R * v_R * r
    
    movsd -88(%rbp), %xmm4
    movsd -112(%rbp), %xmm5  # w_R
    mulsd %xmm5, %xmm4       # rho_R * w_R
    mulsd %xmm0, %xmm4       # rho_R * w_R * r
    
    movsd -168(%rbp), %xmm5  # E_R
    mulsd %xmm0, %xmm5       # E_R * r
    movsd -400(%rbp), %xmm6  # ps
    movsd -392(%rbp), %xmm7  # qs
    mulsd %xmm7, %xmm6       # ps * qs
    movsd -120(%rbp), %xmm7  # p_R
    movsd -96(%rbp), %xmm8   # u_R
    mulsd %xmm8, %xmm7       # p_R * u_R
    subsd %xmm7, %xmm6       # ps*qs - p_R*u_R
    movsd -184(%rbp), %xmm7  # SR
    movsd -392(%rbp), %xmm8  # qs
    subsd %xmm8, %xmm7       # SR - qs
    divsd %xmm7, %xmm6
    addsd %xmm6, %xmm5       # E_star
    
    # flux = flux_R + SR * (U_star - U_R)
    movsd -312(%rbp), %xmm6  # flux_R[0]
    movsd -184(%rbp), %xmm7  # SR
    subsd -232(%rbp), %xmm1  # U_star[0] - U_R[0]
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm6
    movsd %xmm6, -352(%rbp)
    
    movsd -320(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    subsd -240(%rbp), %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm6
    movsd %xmm6, -360(%rbp)
    
    movsd -328(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    subsd -248(%rbp), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm6
    movsd %xmm6, -368(%rbp)
    
    movsd -336(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    subsd -256(%rbp), %xmm4
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm6
    movsd %xmm6, -376(%rbp)
    
    movsd -344(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    subsd -264(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -384(%rbp)
    
    jmp .store_flux_main
    
.hllc_left_star:
    # r = (SL - u_L) / (SL - qs)
    movsd -176(%rbp), %xmm0  # SL
    movsd -40(%rbp), %xmm1   # u_L
    subsd %xmm1, %xmm0       # SL - u_L
    movsd -176(%rbp), %xmm1  # SL
    movsd -392(%rbp), %xmm2  # qs
    subsd %xmm2, %xmm1       # SL - qs
    divsd %xmm1, %xmm0       # r
    
    # U_star components
    movsd -32(%rbp), %xmm1   # rho_L
    mulsd %xmm0, %xmm1       # rho_L * r
    
    movsd -32(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    movsd -392(%rbp), %xmm3  # qs
    mulsd %xmm3, %xmm2
    
    movsd -32(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    movsd -32(%rbp), %xmm4
    movsd -56(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    
    movsd -160(%rbp), %xmm5
    mulsd %xmm0, %xmm5
    movsd -400(%rbp), %xmm6
    movsd -392(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd -64(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    movsd -176(%rbp), %xmm7
    movsd -392(%rbp), %xmm8
    subsd %xmm8, %xmm7
    divsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    # flux = flux_L + SL * (U_star - U_L)
    movsd -272(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    subsd -192(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm6
    movsd %xmm6, -352(%rbp)
    
    movsd -280(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    subsd -200(%rbp), %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm6
    movsd %xmm6, -360(%rbp)
    
    movsd -288(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    subsd -208(%rbp), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm6
    movsd %xmm6, -368(%rbp)
    
    movsd -296(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    subsd -216(%rbp), %xmm4
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm6
    movsd %xmm6, -376(%rbp)
    
    movsd -304(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    subsd -224(%rbp), %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -384(%rbp)
    
    jmp .store_flux_main
    
.hllc_use_left_flux:
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)
    jmp .store_flux_main
    
.hllc_right_path:
    movsd -312(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)
    jmp .store_flux_main
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -352(%rbp)
    movsd %xmm0, -360(%rbp)
    movsd %xmm0, -368(%rbp)
    movsd %xmm0, -376(%rbp)
    movsd %xmm0, -384(%rbp)
    
.store_flux_main:
    mov %r10, %rax
    mov %r11, %rcx
    imul $40, %rcx           # 5*8 bytes per face
    add %rcx, %rax
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -368(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -376(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    inc %r11
    jmp .loop_faces
    
.end_function:
    add $400, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
