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
    sub $320, %rsp
    
    # After all pushes: rbp is at original rsp, return address at 8(%rbp offset from new rbp)
    # 7th arg (flux) is at 48(%rbp) = 8 (return) + 40 (5 saved registers)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    mov 48(%rbp), %r10       # r10 = flux pointer
    mov %r10, -16(%rbp)      # save flux
    
    xor %r11, %r11           # r11 = f (face counter)
    
.loop_faces:
    cmp %r11, %r12
    jl .end_function
    
    # Calculate addresses
    mov %r11, %rax
    imul $56, %rax           # 7*8
    
    # Left state: qp[7*f+...]
    add %r14, %rax
    
    # Right state: qm[7*(f+1)+...] = qm[7*f+7+...]
    mov %r11, %rdx
    imul $56, %rdx
    add $56, %rdx
    add %r13, %rdx
    
    # Load states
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
    
    # Check tiny
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm1, %xmm1
    
    movsd -32(%rbp), %xmm2   # rho_L
    comisd %xmm2, %xmm1
    ja .rho_L_zero
    comisd %xmm0, %xmm2
    jbe .zero_flux
.rho_L_zero:
    
    movsd -88(%rbp), %xmm2   # rho_R
    comisd %xmm2, %xmm1
    ja .rho_R_zero
    comisd %xmm0, %xmm2
    jbe .zero_flux
.rho_R_zero:
    
    movsd -64(%rbp), %xmm2   # p_L
    comisd %xmm2, %xmm1
    ja .p_L_zero
    comisd %xmm0, %xmm2
    jbe .zero_flux
.p_L_zero:
    
    movsd -120(%rbp), %xmm2  # p_R
    comisd %xmm2, %xmm1
    ja .p_R_zero
    comisd %xmm0, %xmm2
    jbe .zero_flux
.p_R_zero:
    
    # Soundspeeds
    movsd -72(%rbp), %xmm0   # gamma_L
    mulsd -64(%rbp), %xmm0   # gamma_L * p_L
    divsd -32(%rbp), %xmm0   # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -144(%rbp)  # c_L
    
    movsd -128(%rbp), %xmm0  # gamma_R
    mulsd -120(%rbp), %xmm0
    divsd -88(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -152(%rbp)  # c_R
    
    # E_L
    movsd -40(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm0, %xmm1       # u_L^2
    movsd -48(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3       # v_L^2
    addsd %xmm3, %xmm1
    movsd -56(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4       # w_L^2
    addsd %xmm4, %xmm1
    mulsd -32(%rbp), %xmm1   # rho_L * (u^2+v^2+w^2)
    mov $1, %eax
    cvtsi2sd %eax, %xmm2
    mov $2, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2       # 0.5
    mulsd %xmm2, %xmm1
    addsd -80(%rbp), %xmm1   # + e_L
    movsd %xmm1, -160(%rbp)  # E_L
    
    # E_R
    movsd -96(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    movsd -104(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -112(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    mulsd -88(%rbp), %xmm1
    mov $1, %eax
    cvtsi2sd %eax, %xmm2
    mov $2, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd -136(%rbp), %xmm1
    movsd %xmm1, -168(%rbp)  # E_R
    
    # SL
    movsd -40(%rbp), %xmm0
    subsd -144(%rbp), %xmm0  # u_L - c_L
    movsd -96(%rbp), %xmm1
    subsd -152(%rbp), %xmm1  # u_R - c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jbe .sl_is_first
    movsd %xmm1, %xmm0
.sl_is_first:
    movsd %xmm0, -176(%rbp)  # SL
    
    # SR
    movsd -40(%rbp), %xmm0
    addsd -144(%rbp), %xmm0  # u_L + c_L
    movsd -96(%rbp), %xmm1
    addsd -152(%rbp), %xmm1  # u_R + c_R
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jae .sr_is_first
    movsd %xmm1, %xmm0
.sr_is_first:
    movsd %xmm0, -184(%rbp)  # SR
    
    # Check hybrid
    test %rbx, %rbx
    jz .do_hllc
    
    mov %r11, %rax
    cmp $0, (%r15, %rax, 8)
    jne .do_hlle
    
    test %r11, %r11
    jz .do_hllc
    mov %r11, %rax
    dec %rax
    cmp $0, (%r15, %rax, 8)
    je .do_hllc
    
.do_hlle:
    # Compute physical fluxes
    # flux_L[0] = rho_L * u_L
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)  # flux_L[0]
    
    # flux_L[1] = rho_L*u_L^2 + p_L
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)  # flux_L[1]
    
    # flux_L[2] = rho_L*u_L*v_L
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)  # flux_L[2]
    
    # flux_L[3] = rho_L*u_L*w_L
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)  # flux_L[3]
    
    # flux_L[4] = (E_L+p_L)*u_L
    movsd -160(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)  # flux_L[4]
    
    # flux_R[0]...
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    
    movsd -168(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    movsd -176(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hlle_use_left
    
    movsd -184(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hlle_use_right
    
    # Interpolate HLLE
    movsd -184(%rbp), %xmm0
    movsd -248(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    subsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -296(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -32(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -212(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -32(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -32(%rbp), %xmm3
    movsd -56(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -220(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    movsd -320(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -168(%rbp), %xmm2
    movsd -160(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    jmp .store
    
.hlle_use_left:
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    jmp .store
    
.hlle_use_right:
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    jmp .store
    
.do_hllc:
    # HLLC
    movsd -176(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_left
    
    # Compute qs and ps
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm4, %xmm5
    
    movsd -32(%rbp), %xmm6
    movsd -40(%rbp), %xmm7
    movsd -176(%rbp), %xmm8
    movsd %xmm8, %xmm9
    subsd %xmm7, %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm10, %xmm11
    
    subsd %xmm11, %xmm5
    movsd -64(%rbp), %xmm11
    movsd -120(%rbp), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm11, %xmm5
    
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm5
    movsd %xmm5, -256(%rbp)  # qs
    
    # ps
    movsd -32(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd -256(%rbp), %xmm4
    movsd %xmm4, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd -64(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -264(%rbp)  # ps
    
    movsd -256(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_left_star
    
    movsd -184(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_right
    
.hllc_right_star:
    # r = (SR - u_R) / (SR - qs)
    movsd -184(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, -272(%rbp)  # r
    
    # flux = flux_R + S*(U_star - U_R)
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    
    movsd -168(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    # Add S*(U_star - U_R)
    # flux[0] += SR * (rho_R*r - rho_R)
    movsd -88(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    # flux[1] += SR * (rho_R*r*qs - rho_R*u_R)
    movsd -88(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -212(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -212(%rbp)
    
    # flux[2] += SR * (rho_R*r*v_R - rho_R*v_R)
    movsd -88(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -216(%rbp)
    
    # flux[3] += SR * (rho_R*r*w_R - rho_R*w_R)
    movsd -88(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -220(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -220(%rbp)
    
    # flux[4] += SR * (E_R*r + (ps*qs - p_R*u_R)/(SR-qs) - E_R)
    movsd -168(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -184(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -224(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -224(%rbp)
    
    jmp .store
    
.hllc_left_star:
    # r = (SL - u_L) / (SL - qs)
    movsd -176(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, -272(%rbp)  # r
    
    # flux = flux_L + S*(U_star - U_L)
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    
    movsd -160(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    # Add S*(U_star - U_L)
    movsd -32(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -212(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -212(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -216(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -220(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -220(%rbp)
    
    movsd -160(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -176(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -224(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -224(%rbp)
    
    jmp .store
    
.hllc_left:
    # Use left physical flux
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    
    movsd -160(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    jmp .store
    
.hllc_right:
    # Use right physical flux
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -212(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -104(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -220(%rbp)
    
    movsd -168(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    jmp .store
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -208(%rbp)
    movsd %xmm0, -212(%rbp)
    movsd %xmm0, -216(%rbp)
    movsd %xmm0, -220(%rbp)
    movsd %xmm0, -224(%rbp)
    
.store:
    mov -16(%rbp), %rax
    mov %r11, %rcx
    imul $40, %rcx
    add %rcx, %rax
    
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -212(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -220(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    inc %r11
    jmp .loop_faces
    
.end_function:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
