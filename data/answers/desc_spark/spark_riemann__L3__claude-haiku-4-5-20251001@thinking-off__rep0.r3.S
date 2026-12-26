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
    sub $336, %rsp
    
    # Stack layout after prologue:
    # -8(%rbp): tiny
    # -16(%rbp): flux pointer
    # -32 to -136: left/right state storage
    # ... other local variables
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    mov 16(%rbp), %r10       # r10 = flux pointer (7th arg is at 16(%rbp) after pushes)
    mov %r10, -16(%rbp)      # save flux
    
    xor %r11, %r11           # r11 = f (face counter)
    
.loop_faces:
    cmp %r12, %r11
    jge .end_function
    
    # Calculate addresses for left and right states
    mov %r11, %rax
    imul $56, %rax           # 7*8 bytes per cell
    add %r14, %rax           # Left state at qp[7*f+...]
    
    mov %r11, %rdx
    add $1, %rdx
    imul $56, %rdx           # 7*8 bytes
    add %r13, %rdx           # Right state at qm[7*(f+1)+...]
    
    # Load left state (from qp)
    movsd (%rax), %xmm0
    movsd %xmm0, -24(%rbp)   # rho_L
    movsd 8(%rax), %xmm0
    movsd %xmm0, -32(%rbp)   # u_L
    movsd 16(%rax), %xmm0
    movsd %xmm0, -40(%rbp)   # v_L
    movsd 24(%rax), %xmm0
    movsd %xmm0, -48(%rbp)   # w_L
    movsd 32(%rax), %xmm0
    movsd %xmm0, -56(%rbp)   # p_L
    movsd 40(%rax), %xmm0
    movsd %xmm0, -64(%rbp)   # gamma_L
    movsd 48(%rax), %xmm0
    movsd %xmm0, -72(%rbp)   # e_L
    
    # Load right state (from qm)
    movsd (%rdx), %xmm0
    movsd %xmm0, -80(%rbp)   # rho_R
    movsd 8(%rdx), %xmm0
    movsd %xmm0, -88(%rbp)   # u_R
    movsd 16(%rdx), %xmm0
    movsd %xmm0, -96(%rbp)   # v_R
    movsd 24(%rdx), %xmm0
    movsd %xmm0, -104(%rbp)  # w_R
    movsd 32(%rdx), %xmm0
    movsd %xmm0, -112(%rbp)  # p_R
    movsd 40(%rdx), %xmm0
    movsd %xmm0, -120(%rbp)  # gamma_R
    movsd 48(%rdx), %xmm0
    movsd %xmm0, -128(%rbp)  # e_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm1    # tiny
    xorpd %xmm0, %xmm0
    
    movsd -24(%rbp), %xmm2   # rho_L
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .rho_L_ok
    cmp $0, %xmm2            # Check if rho_L is in (0, tiny)
    je .rho_L_ok
    jmp .zero_flux
.rho_L_ok:
    
    movsd -80(%rbp), %xmm2   # rho_R
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .rho_R_ok
    jmp .zero_flux
.rho_R_ok:
    
    movsd -56(%rbp), %xmm2   # p_L
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .p_L_ok
    jmp .zero_flux
.p_L_ok:
    
    movsd -112(%rbp), %xmm2  # p_R
    comisd %xmm0, %xmm2
    jbe .zero_flux
    comisd %xmm2, %xmm1
    jb .p_R_ok
    jmp .zero_flux
.p_R_ok:
    
    # Compute sound speeds
    movsd -64(%rbp), %xmm0   # gamma_L
    mulsd -56(%rbp), %xmm0   # gamma_L * p_L
    divsd -24(%rbp), %xmm0   # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp)  # c_L
    
    movsd -120(%rbp), %xmm0  # gamma_R
    mulsd -112(%rbp), %xmm0  # gamma_R * p_R
    divsd -80(%rbp), %xmm0   # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -144(%rbp)  # c_R
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + e_L
    movsd -32(%rbp), %xmm0   # u_L
    mulsd %xmm0, %xmm0       # u_L^2
    movsd -40(%rbp), %xmm1   # v_L
    mulsd %xmm1, %xmm1       # v_L^2
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1   # w_L
    mulsd %xmm1, %xmm1       # w_L^2
    addsd %xmm1, %xmm0       # u_L^2 + v_L^2 + w_L^2
    mulsd -24(%rbp), %xmm0   # rho_L * (...)
    mov $2, %eax
    cvtsi2sd %eax, %xmm1
    divsd %xmm1, %xmm0       # 0.5 * rho_L * (...)
    addsd -72(%rbp), %xmm0   # + e_L
    movsd %xmm0, -152(%rbp)  # E_L
    
    # Compute E_R
    movsd -88(%rbp), %xmm0   # u_R
    mulsd %xmm0, %xmm0
    movsd -96(%rbp), %xmm1   # v_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1  # w_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -80(%rbp), %xmm0
    mov $2, %eax
    cvtsi2sd %eax, %xmm1
    divsd %xmm1, %xmm0
    addsd -128(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)  # E_R
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd -32(%rbp), %xmm0   # u_L
    subsd -136(%rbp), %xmm0  # u_L - c_L
    movsd -88(%rbp), %xmm1   # u_R
    subsd -144(%rbp), %xmm1  # u_R - c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jbe .sl_use_left
    movsd %xmm1, %xmm0
.sl_use_left:
    movsd %xmm0, -168(%rbp)  # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd -32(%rbp), %xmm0   # u_L
    addsd -136(%rbp), %xmm0  # u_L + c_L
    movsd -88(%rbp), %xmm1   # u_R
    addsd -144(%rbp), %xmm1  # u_R + c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jae .sr_use_left
    movsd %xmm1, %xmm0
.sr_use_left:
    movsd %xmm0, -176(%rbp)  # SR
    
    # Compute conserved vectors and physical fluxes
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # flux_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    movsd %xmm0, -184(%rbp)  # rho_L for U_L[0]
    mulsd %xmm1, %xmm0      # rho_L * u_L
    movsd %xmm0, -192(%rbp) # flux_L[0]
    
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_L * u_L
    movsd %xmm0, -200(%rbp) # rho_L*u_L for U_L[1]
    mulsd %xmm1, %xmm0      # rho_L * u_L^2
    addsd -56(%rbp), %xmm0  # + p_L
    movsd %xmm0, -208(%rbp) # flux_L[1]
    
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_L * u_L
    movsd %xmm0, %xmm2
    movsd -40(%rbp), %xmm1
    movsd %xmm2, -216(%rbp) # rho_L*u_L*v_L for U_L[2], first compute rho_L*u_L
    mulsd %xmm1, %xmm2      # rho_L * u_L * v_L
    movsd %xmm2, -224(%rbp) # flux_L[2]
    
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_L * u_L
    movsd %xmm0, %xmm2
    movsd -48(%rbp), %xmm1
    movsd %xmm2, -232(%rbp) # rho_L*u_L*w_L for U_L[3]
    mulsd %xmm1, %xmm2      # rho_L * u_L * w_L
    movsd %xmm2, -240(%rbp) # flux_L[3]
    
    movsd -152(%rbp), %xmm0 # E_L
    addsd -56(%rbp), %xmm0  # E_L + p_L
    mulsd -32(%rbp), %xmm0  # (E_L + p_L) * u_L
    movsd %xmm0, -248(%rbp) # flux_L[4]
    
    # Same for right side
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd %xmm0, -256(%rbp) # rho_R for U_R[0]
    mulsd %xmm1, %xmm0      # rho_R * u_R
    movsd %xmm0, -264(%rbp) # flux_R[0]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_R * u_R
    movsd %xmm0, -272(%rbp) # rho_R*u_R for U_R[1]
    mulsd %xmm1, %xmm0      # rho_R * u_R^2
    addsd -112(%rbp), %xmm0 # + p_R
    movsd %xmm0, -280(%rbp) # flux_R[1]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_R * u_R
    movsd %xmm0, %xmm2
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm2      # rho_R * u_R * v_R
    movsd %xmm2, -288(%rbp) # flux_R[2]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_R * u_R
    movsd %xmm0, %xmm2
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm2      # rho_R * u_R * w_R
    movsd %xmm2, -296(%rbp) # flux_R[3]
    
    movsd -160(%rbp), %xmm0 # E_R
    addsd -112(%rbp), %xmm0 # E_R + p_R
    mulsd -88(%rbp), %xmm0  # (E_R + p_R) * u_R
    movsd %xmm0, -304(%rbp) # flux_R[4]
    
    # Check hybrid flag
    test %rbx, %rbx
    jz .do_hllc_main
    
    # Check shock flags
    mov %r11, %rax
    mov (%r15, %rax, 8), %rcx  # shock[f]
    test %rcx, %rcx
    jnz .do_hlle_main
    
    mov %r11, %rax
    test %rax, %rax
    jz .do_hllc_main
    dec %rax
    mov (%r15, %rax, 8), %rcx  # shock[f-1]
    test %rcx, %rcx
    jz .do_hllc_main
    
.do_hlle_main:
    # HLLE solver
    movsd -168(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .hlle_use_left
    
    movsd -176(%rbp), %xmm0  # SR
    comisd %xmm0, %xmm1
    jb .hlle_use_right
    
    # HLLE interpolate
    movsd -176(%rbp), %xmm0  # SR
    movsd -192(%rbp), %xmm1  # flux_L[0]
    mulsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1  # SL
    movsd -264(%rbp), %xmm2  # flux_R[0]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -256(%rbp), %xmm2  # rho_R
    movsd -184(%rbp), %xmm3  # rho_L
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)  # result[0]
    
    movsd -176(%rbp), %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -32(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)  # result[1]
    
    movsd -176(%rbp), %xmm0
    movsd -224(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)  # result[2]
    
    jmp .store_flux
    
.hlle_use_left:
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    jmp .store_flux
    
.hlle_use_right:
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    jmp .store_flux
    
.do_hllc_main:
    # HLLC solver
    movsd -168(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .hllc_use_left
    
    # SL < 0, compute contact speed
    movsd -80(%rbp), %xmm0   # rho_R
    movsd -88(%rbp), %xmm1   # u_R
    movsd -176(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2       # SR - u_R
    mulsd %xmm0, %xmm2       # rho_R * (SR - u_R)
    mulsd %xmm1, %xmm2       # rho_R * u_R * (SR - u_R)
    
    movsd -24(%rbp), %xmm0   # rho_L
    movsd -32(%rbp), %xmm1   # u_L
    movsd -168(%rbp), %xmm3  # SL
    subsd %xmm1, %xmm3       # SL - u_L
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4       # rho_L * (SL - u_L)
    movsd %xmm1, %xmm5
    mulsd %xmm4, %xmm5       # rho_L * u_L * (SL - u_L)
    subsd %xmm5, %xmm2       # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    
    movsd -56(%rbp), %xmm0   # p_L
    movsd -112(%rbp), %xmm1  # p_R
    subsd %xmm1, %xmm0       # p_L - p_R
    addsd %xmm0, %xmm2       # numerator for qs
    
    movsd -80(%rbp), %xmm0   # rho_R
    movsd -176(%rbp), %xmm1  # SR
    movsd -88(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm1       # SR - u_R
    mulsd %xmm0, %xmm1       # rho_R * (SR - u_R)
    
    movsd -24(%rbp), %xmm0   # rho_L
    movsd -168(%rbp), %xmm3  # SL
    movsd -32(%rbp), %xmm4   # u_L
    subsd %xmm4, %xmm3       # SL - u_L
    mulsd %xmm0, %xmm3       # rho_L * (SL - u_L)
    subsd %xmm3, %xmm1       # denominator for qs
    
    divsd %xmm1, %xmm2       # qs
    movsd %xmm2, -336(%rbp)  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd -24(%rbp), %xmm0   # rho_L
    movsd -168(%rbp), %xmm1  # SL
    movsd -32(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    mulsd %xmm0, %xmm1       # rho_L * (SL - u_L)
    movsd -336(%rbp), %xmm0  # qs
    subsd %xmm2, %xmm0       # qs - u_L
    mulsd %xmm1, %xmm0       # rho_L * (SL - u_L) * (qs - u_L)
    addsd -56(%rbp), %xmm0   # + p_L
    movsd %xmm0, -344(%rbp)  # ps (stored temporarily, will be used)
    
    movsd -336(%rbp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .hllc_left_star_path
    
    movsd -176(%rbp), %xmm0  # SR
    comisd %xmm0, %xmm1
    jb .hllc_right_path
    
.hllc_right_star_path:
    # Use right star state, S = SR
    movsd -176(%rbp), %xmm0  # SR
    movsd -88(%rbp), %xmm1   # u_R
    subsd %xmm1, %xmm0       # SR - u_R
    movsd -336(%rbp), %xmm1  # qs
    movsd -176(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2       # SR - qs
    divsd %xmm2, %xmm0       # r = (SR - u_R) / (SR - qs)
    movsd %xmm0, -352(%rbp)  # r
    
    # flux = flux_R + SR * (U_star - U_R)
    movsd -264(%rbp), %xmm0  # flux_R[0]
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd -176(%rbp), %xmm0  # SR
    movsd -80(%rbp), %xmm1   # rho_R
    movsd -352(%rbp), %xmm2  # r
    mulsd %xmm2, %xmm1       # rho_R * r
    movsd -80(%rbp), %xmm2
    subsd %xmm2, %xmm1       # rho_R*r - rho_R
    mulsd %xmm0, %xmm1
    movsd -312(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -312(%rbp)  # flux[0]
    
    movsd -176(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -336(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -320(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -320(%rbp)  # flux[1]
    
    movsd -176(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -328(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -328(%rbp)  # flux[2]
    
    jmp .store_flux
    
.hllc_left_star_path:
    # Use left star state, S = SL
    movsd -168(%rbp), %xmm0  # SL
    movsd -32(%rbp), %xmm1   # u_L
    subsd %xmm1, %xmm0       # SL - u_L
    movsd -336(%rbp), %xmm1  # qs
    movsd -168(%rbp), %xmm2  # SL
    subsd %xmm1, %xmm2       # SL - qs
    divsd %xmm2, %xmm0       # r
    movsd %xmm0, -352(%rbp)
    
    # flux = flux_L + SL * (U_star - U_L)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -312(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -312(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -336(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -320(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -320(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -328(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -328(%rbp)
    
    jmp .store_flux
    
.hllc_use_left:
    # Use left physical flux directly
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    jmp .store_flux
    
.hllc_right_path:
    # Use right physical flux directly
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    jmp .store_flux
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -312(%rbp)
    movsd %xmm0, -320(%rbp)
    movsd %xmm0, -328(%rbp)
    
.store_flux:
    mov -16(%rbp), %rax      # flux pointer
    mov %r11, %rcx
    imul $40, %rcx           # 5*8 bytes per face
    add %rcx, %rax
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    inc %r11
    jmp .loop_faces
    
.end_function:
    add $336, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
