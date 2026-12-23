.text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $512, %rsp
    
    # Parameters: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    mov %rdi, %r12        # n
    mov %rsi, %r13        # qm
    mov %rdx, %r14        # qp
    mov %rcx, %r15        # shock
    mov %r8, %rbx         # hybrid
    movsd %xmm0, -8(%rbp) # save tiny
    mov %r9, %r10         # flux
    
    xor %r11, %r11        # face counter
    
.L_face_loop:
    cmp %r11, %r12
    jge .L_done
    
    # Offsets: face * 56 = face * 7 * 8
    mov %r11, %rax
    imul $56, %rax        # left offset (qp)
    mov %r11, %rcx
    inc %rcx
    imul $56, %rcx        # right offset (qm)
    
    # Load left state from qp (right face of cell f-1)
    lea (%rsp), %r8
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, (%r8)    # rho_L
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 8(%r8)   # u_L
    movsd 16(%r14,%rax), %xmm0
    movsd %xmm0, 16(%r8)  # v_L
    movsd 24(%r14,%rax), %xmm0
    movsd %xmm0, 24(%r8)  # w_L
    movsd 32(%r14,%rax), %xmm0
    movsd %xmm0, 32(%r8)  # p_L
    movsd 40(%r14,%rax), %xmm0
    movsd %xmm0, 40(%r8)  # gamma_L
    movsd 48(%r14,%rax), %xmm0
    movsd %xmm0, 48(%r8)  # e_L
    
    # Load right state from qm (left face of cell f)
    movsd (%r13,%rcx), %xmm0
    movsd %xmm0, 56(%r8)  # rho_R
    movsd 8(%r13,%rcx), %xmm0
    movsd %xmm0, 64(%r8)  # u_R
    movsd 16(%r13,%rcx), %xmm0
    movsd %xmm0, 72(%r8)  # v_R
    movsd 24(%r13,%rcx), %xmm0
    movsd %xmm0, 80(%r8)  # w_R
    movsd 32(%r13,%rcx), %xmm0
    movsd %xmm0, 88(%r8)  # p_R
    movsd 40(%r13,%rcx), %xmm0
    movsd %xmm0, 96(%r8)  # gamma_R
    movsd 48(%r13,%rcx), %xmm0
    movsd %xmm0, 104(%r8) # e_R
    
    # Check tiny values: 0 < value < tiny => zero flux
    movsd -8(%rbp), %xmm7
    xorpd %xmm6, %xmm6
    
    movsd (%r8), %xmm0
    ucomisd %xmm6, %xmm0
    jbe .L_check_pL
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
.L_check_pL:
    movsd 32(%r8), %xmm0
    ucomisd %xmm6, %xmm0
    jbe .L_check_rhoR
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
.L_check_rhoR:
    movsd 56(%r8), %xmm0
    ucomisd %xmm6, %xmm0
    jbe .L_check_pR
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
.L_check_pR:
    movsd 88(%r8), %xmm0
    ucomisd %xmm6, %xmm0
    jbe .L_continue_calcs
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
.L_continue_calcs:
    # Compute sound speeds and energies
    movq $0x3fe0000000000000, %rax  # 0.5
    movq %rax, %xmm5
    
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 40(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    divsd (%r8), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%r8)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%r8), %xmm0
    mulsd 88(%r8), %xmm0
    divsd 56(%r8), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%r8)
    
    # E_L = 0.5 * rho_L * (u^2 + v^2 + w^2) + e_L
    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    mulsd (%r8), %xmm0
    addsd 48(%r8), %xmm0
    movsd %xmm0, 128(%r8)
    
    # E_R
    movsd 64(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    mulsd 56(%r8), %xmm0
    addsd 104(%r8), %xmm0
    movsd %xmm0, 136(%r8)
    
    # Conserved vectors U_L = (rho, rho*u, rho*v, rho*w, E)
    movsd (%r8), %xmm0
    movsd %xmm0, 144(%r8)
    movsd 8(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 152(%r8)
    movsd 16(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 160(%r8)
    movsd 24(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 168(%r8)
    movsd 128(%r8), %xmm0
    movsd %xmm0, 176(%r8)
    
    # Conserved vectors U_R
    movsd 56(%r8), %xmm0
    movsd %xmm0, 184(%r8)
    movsd 64(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 192(%r8)
    movsd 72(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 200(%r8)
    movsd 80(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 208(%r8)
    movsd 136(%r8), %xmm0
    movsd %xmm0, 216(%r8)
    
    # Physical fluxes F_L = (rho*u, rho*u^2 + p, rho*u*v, rho*u*w, (E+p)*u)
    movsd 152(%r8), %xmm0
    movsd %xmm0, 224(%r8)
    movsd 8(%r8), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r8), %xmm1
    movsd %xmm1, 232(%r8)
    movsd 160(%r8), %xmm1
    mulsd 8(%r8), %xmm1
    movsd %xmm1, 240(%r8)
    movsd 168(%r8), %xmm1
    mulsd 8(%r8), %xmm1
    movsd %xmm1, 248(%r8)
    movsd 128(%r8), %xmm0
    addsd 32(%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, 256(%r8)
    
    # Physical fluxes F_R
    movsd 192(%r8), %xmm0
    movsd %xmm0, 264(%r8)
    movsd 64(%r8), %xmm1
    mulsd %xmm0, %xmm1
    addsd 88(%r8), %xmm1
    movsd %xmm1, 272(%r8)
    movsd 200(%r8), %xmm1
    mulsd 64(%r8), %xmm1
    movsd %xmm1, 280(%r8)
    movsd 208(%r8), %xmm1
    mulsd 64(%r8), %xmm1
    movsd %xmm1, 288(%r8)
    movsd 136(%r8), %xmm0
    addsd 88(%r8), %xmm0
    mulsd 64(%r8), %xmm0
    movsd %xmm0, 296(%r8)
    
    # Wave speeds: SL = min(u_L - c_L, u_R - c_R), SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%r8), %xmm0
    subsd 112(%r8), %xmm0
    movsd 64(%r8), %xmm1
    subsd 120(%r8), %xmm1
    ucomisd %xmm1, %xmm0
    jb .L_sl_use_xmm0
    movsd %xmm1, %xmm0
.L_sl_use_xmm0:
    movsd %xmm0, 304(%r8)
    
    movsd 8(%r8), %xmm0
    addsd 112(%r8), %xmm0
    movsd 64(%r8), %xmm1
    addsd 120(%r8), %xmm1
    ucomisd %xmm1, %xmm0
    ja .L_sr_use_xmm0
    movsd %xmm1, %xmm0
.L_sr_use_xmm0:
    movsd %xmm0, 312(%r8)
    
    # Choose HLLE or HLLC
    test %rbx, %rbx
    jz .L_hllc
    
    mov %r11, %rax
    mov (%r15,%rax,8), %rcx
    test %rcx, %rcx
    jnz .L_hlle
    
    inc %rax
    mov (%r15,%rax,8), %rcx
    test %rcx, %rcx
    jnz .L_hlle
    
.L_hllc:
    movsd 304(%r8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .L_hllc_left
    
    # Compute qs and ps
    movsd 312(%r8), %xmm0
    movsd 64(%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%r8), %xmm2
    mulsd %xmm0, %xmm2
    
    movsd 304(%r8), %xmm0
    movsd 8(%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd (%r8), %xmm3
    mulsd %xmm0, %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd 64(%r8), %xmm0
    mulsd 56(%r8), %xmm0
    movsd 312(%r8), %xmm1
    movsd 64(%r8), %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 8(%r8), %xmm1
    mulsd (%r8), %xmm1
    movsd 304(%r8), %xmm3
    movsd 8(%r8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    addsd 32(%r8), %xmm0
    subsd 88(%r8), %xmm0
    
    divsd %xmm2, %xmm0
    movsd %xmm0, 320(%r8)  # qs
    
    movsd 304(%r8), %xmm0
    movsd 8(%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%r8), %xmm1
    movsd 8(%r8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    mulsd (%r8), %xmm0
    addsd 32(%r8), %xmm0
    movsd %xmm0, 328(%r8)  # ps
    
    movsd 320(%r8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .L_hllc_left_star
    
    movsd 312(%r8), %xmm0
    ucomisd %xmm1, %xmm0
    jae .L_hllc_right_star
    
    jmp .L_hllc_right
    
.L_hllc_left_star:
    movsd 304(%r8), %xmm0
    movsd 8(%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd 304(%r8), %xmm1
    movsd 320(%r8), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 336(%r8)  # r
    
    movsd %xmm0, %xmm1
    mulsd (%r8), %xmm1
    movsd %xmm1, 344(%r8)
    
    movsd 320(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 352(%r8)
    
    movsd 16(%r8), %xmm0
    mulsd (%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd %xmm0, 360(%r8)
    
    movsd 24(%r8), %xmm0
    mulsd (%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd %xmm0, 368(%r8)
    
    movsd 128(%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd 328(%r8), %xmm1
    mulsd 320(%r8), %xmm1
    movsd 32(%r8), %xmm2
    mulsd 8(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 304(%r8), %xmm2
    movsd 320(%r8), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 376(%r8)
    
    jmp .L_hllc_compute_flux_star
    
.L_hllc_right_star:
    movsd 312(%r8), %xmm0
    movsd 64(%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd 312(%r8), %xmm1
    movsd 320(%r8), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 336(%r8)  # r
    
    movsd %xmm0, %xmm1
    mulsd 56(%r8), %xmm1
    movsd %xmm1, 344(%r8)
    
    movsd 320(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 352(%r8)
    
    movsd 72(%r8), %xmm0
    mulsd 56(%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd %xmm0, 360(%r8)
    
    movsd 80(%r8), %xmm0
    mulsd 56(%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd %xmm0, 368(%r8)
    
    movsd 136(%r8), %xmm0
    mulsd 336(%r8), %xmm0
    movsd 328(%r8), %xmm1
    mulsd 320(%r8), %xmm1
    movsd 88(%r8), %xmm2
    mulsd 64(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    movsd 320(%r8), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 376(%r8)
    
    movsd 312(%r8), %xmm0
    movsd %xmm0, 304(%r8)  # Use SR as S for right side
    
    jmp .L_hllc_compute_flux_star
    
.L_hllc_left:
    movsd 224(%r8), %xmm0
    movsd %xmm0, 384(%r8)
    movsd 232(%r8), %xmm0
    movsd %xmm0, 392(%r8)
    movsd 240(%r8), %xmm0
    movsd %xmm0, 400(%r8)
    movsd 248(%r8), %xmm0
    movsd %xmm0, 408(%r8)
    movsd 256(%r8), %xmm0
    movsd %xmm0, 416(%r8)
    
    jmp .L_write_flux
    
.L_hllc_right:
    movsd 264(%r8), %xmm0
    movsd %xmm0, 384(%r8)
    movsd 272(%r8), %xmm0
    movsd %xmm0, 392(%r8)
    movsd 280(%r8), %xmm0
    movsd %xmm0, 400(%r8)
    movsd 288(%r8), %xmm0
    movsd %xmm0, 408(%r8)
    movsd 296(%r8), %xmm0
    movsd %xmm0, 416(%r8)
    
    jmp .L_write_flux
    
.L_hllc_compute_flux_star:
    # For left: use F_L; for right: use F_R
    movsd 320(%r8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .L_hllc_star_left
    
    # Right side computation
    movsd 264(%r8), %xmm0
    movsd 344(%r8), %xmm1
    subsd 184(%r8), %xmm1
    movsd 312(%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 384(%r8)
    
    movsd 272(%r8), %xmm0
    movsd 352(%r8), %xmm1
    subsd 192(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 392(%r8)
    
    movsd 280(%r8), %xmm0
    movsd 360(%r8), %xmm1
    subsd 200(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 400(%r8)
    
    movsd 288(%r8), %xmm0
    movsd 368(%r8), %xmm1
    subsd 208(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 408(%r8)
    
    movsd 296(%r8), %xmm0
    movsd 376(%r8), %xmm1
    subsd 216(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 416(%r8)
    
    jmp .L_write_flux
    
.L_hllc_star_left:
    movsd 224(%r8), %xmm0
    movsd 344(%r8), %xmm1
    subsd 144(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 384(%r8)
    
    movsd 232(%r8), %xmm0
    movsd 352(%r8), %xmm1
    subsd 152(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 392(%r8)
    
    movsd 240(%r8), %xmm0
    movsd 360(%r8), %xmm1
    subsd 160(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 400(%r8)
    
    movsd 248(%r8), %xmm0
    movsd 368(%r8), %xmm1
    subsd 168(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 408(%r8)
    
    movsd 256(%r8), %xmm0
    movsd 376(%r8), %xmm1
    subsd 176(%r8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 416(%r8)
    
    jmp .L_write_flux
    
.L_hlle:
    movsd 304(%r8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .L_hlle_left
    
    movsd 312(%r8), %xmm0
    ucomisd %xmm1, %xmm0
    jb .L_hlle_right
    
    # General HLLE formula
    movsd 312(%r8), %xmm0
    movsd 304(%r8), %xmm1
    subsd %xmm1, %xmm0
    
    movsd 312(%r8), %xmm1
    mulsd 224(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd 264(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    mulsd 304(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd 184(%r8), %xmm3
    subsd 144(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 384(%r8)
    
    movsd 312(%r8), %xmm1
    mulsd 232(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd 272(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    mulsd 304(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd 192(%r8), %xmm3
    subsd 152(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 392(%r8)
    
    movsd 312(%r8), %xmm1
    mulsd 240(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd 280(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    mulsd 304(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd 200(%r8), %xmm3
    subsd 160(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 400(%r8)
    
    movsd 312(%r8), %xmm1
    mulsd 248(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd 288(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    mulsd 304(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd 208(%r8), %xmm3
    subsd 168(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 408(%r8)
    
    movsd 312(%r8), %xmm1
    mulsd 256(%r8), %xmm1
    movsd 304(%r8), %xmm2
    mulsd 296(%r8), %xmm2
    subsd %xmm2, %xmm1
    movsd 312(%r8), %xmm2
    mulsd 304(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd 216(%r8), %xmm3
    subsd 176(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 416(%r8)
    
    jmp .L_write_flux
    
.L_hlle_left:
    movsd 224(%r8), %xmm0
    movsd %xmm0, 384(%r8)
    movsd 232(%r8), %xmm0
    movsd %xmm0, 392(%r8)
    movsd 240(%r8), %xmm0
    movsd %xmm0, 400(%r8)
    movsd 248(%r8), %xmm0
    movsd %xmm0, 408(%r8)
    movsd 256(%r8), %xmm0
    movsd %xmm0, 416(%r8)
    
    jmp .L_write_flux
    
.L_hlle_right:
    movsd 264(%r8), %xmm0
    movsd %xmm0, 384(%r8)
    movsd 272(%r8), %xmm0
    movsd %xmm0, 392(%r8)
    movsd 280(%r8), %xmm0
    movsd %xmm0, 400(%r8)
    movsd 288(%r8), %xmm0
    movsd %xmm0, 408(%r8)
    movsd 296(%r8), %xmm0
    movsd %xmm0, 416(%r8)
    
.L_write_flux:
    mov %r11, %rax
    imul $40, %rax
    
    movsd 384(%r8), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd 392(%r8), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd 400(%r8), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd 408(%r8), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd 416(%r8), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    jmp .L_next_face
    
.L_zero_flux:
    mov %r11, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    
.L_next_face:
    inc %r11
    jmp .L_face_loop
    
.L_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
