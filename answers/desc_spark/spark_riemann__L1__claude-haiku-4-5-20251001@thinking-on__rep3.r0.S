.section .rodata
.align 8
.half: .double 0.5
.one: .double 1.0
.neg_one: .double -1.0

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
    sub $640, %rsp
    
    # Save inputs
    # rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14
    mov %r9, %r15
    movsd %xmm0, -56(%rbp)
    mov %r8, -64(%rbp)
    
    xor %rbx, %rbx
    
.L_face_loop:
    cmp %rbx, %rdi
    jge .L_end_faces
    
    # Calculate offsets: L at 56*f, R at 56*(f+1)
    mov $56, %rax
    imul %rbx, %rax
    mov %rax, %rcx
    add $56, %rax
    mov %rax, %rdx
    
    # Load L state from qp[56*f:56*f+56]
    movsd (%r13,%rcx), %xmm1
    movsd 8(%r13,%rcx), %xmm2
    movsd 16(%r13,%rcx), %xmm3
    movsd 24(%r13,%rcx), %xmm4
    movsd 32(%r13,%rcx), %xmm5
    movsd 40(%r13,%rcx), %xmm6
    movsd 48(%r13,%rcx), %xmm7
    
    movsd %xmm1, -128(%rbp)
    movsd %xmm2, -136(%rbp)
    movsd %xmm3, -144(%rbp)
    movsd %xmm4, -152(%rbp)
    movsd %xmm5, -160(%rbp)
    movsd %xmm6, -168(%rbp)
    movsd %xmm7, -176(%rbp)
    
    # Load R state from qm[56*(f+1):56*(f+1)+56]
    movsd (%r12,%rdx), %xmm1
    movsd 8(%r12,%rdx), %xmm2
    movsd 16(%r12,%rdx), %xmm3
    movsd 24(%r12,%rdx), %xmm4
    movsd 32(%r12,%rdx), %xmm5
    movsd 40(%r12,%rdx), %xmm6
    movsd 48(%r12,%rdx), %xmm7
    
    movsd %xmm1, -184(%rbp)
    movsd %xmm2, -192(%rbp)
    movsd %xmm3, -200(%rbp)
    movsd %xmm4, -208(%rbp)
    movsd %xmm5, -216(%rbp)
    movsd %xmm6, -224(%rbp)
    movsd %xmm7, -232(%rbp)
    
    # Check for tiny: if any of rho_L, rho_R, p_L, p_R < tiny, flux=0
    movsd -56(%rbp), %xmm0
    
    movsd -128(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .L_zero_flux
    
    movsd -184(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .L_zero_flux
    
    movsd -160(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .L_zero_flux
    
    movsd -216(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .L_zero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -160(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -128(%rbp), %xmm0
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -240(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -224(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -184(%rbp), %xmm0
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -248(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -136(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -192(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    subsd %xmm2, %xmm1
    
    cmpltsd %xmm0, %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -136(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -192(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd %xmm1, %xmm2
    cmpltsd %xmm1, %xmm0
    andpd %xmm0, %xmm2
    movsd %xmm2, -264(%rbp)
    
    # Compute kinetic energy terms and conserved variables
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -136(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd -192(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    # U_L = [rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L]
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)
    
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    
    # U_R
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)
    
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -392(%rbp)
    
    # F_L = [rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L]
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -408(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -416(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -424(%rbp)
    
    movsd -272(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -432(%rbp)
    
    # F_R
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -440(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -448(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -456(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -464(%rbp)
    
    movsd -280(%rbp), %xmm0
    movsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -472(%rbp)
    
    # Choose solver: HLLE or HLLC
    mov -64(%rbp), %rax
    test %rax, %rax
    jz .L_hllc
    
    # Check shock flags
    mov %rbx, %rax
    mov (%r14,%rax,8), %rcx
    test %rcx, %rcx
    jnz .L_hlle
    
    mov %rbx, %rax
    inc %rax
    mov (%r14,%rax,8), %rcx
    test %rcx, %rcx
    jz .L_hllc
    
.L_hlle:
    movsd -256(%rbp), %xmm8
    movsd -264(%rbp), %xmm9
    xorpd %xmm0, %xmm0
    
    cmpltsd %xmm8, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .L_hlle_check_sr
    
    movsd -400(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    movsd -416(%rbp), %xmm2
    movsd -424(%rbp), %xmm3
    movsd -432(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hlle_check_sr:
    xorpd %xmm0, %xmm0
    cmpltsd %xmm9, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .L_hlle_general
    
    movsd -440(%rbp), %xmm0
    movsd -448(%rbp), %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    movsd -472(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hlle_general:
    movsd -256(%rbp), %xmm8
    movsd -264(%rbp), %xmm9
    subsd %xmm8, %xmm9
    
    movsd -400(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    movsd -416(%rbp), %xmm2
    movsd -424(%rbp), %xmm3
    movsd -432(%rbp), %xmm4
    
    movsd -264(%rbp), %xmm10
    mulsd %xmm10, %xmm0
    mulsd %xmm10, %xmm1
    mulsd %xmm10, %xmm2
    mulsd %xmm10, %xmm3
    mulsd %xmm10, %xmm4
    
    movsd -440(%rbp), %xmm11
    movsd -448(%rbp), %xmm12
    movsd -456(%rbp), %xmm13
    movsd -464(%rbp), %xmm14
    movsd -472(%rbp), %xmm15
    
    movsd -256(%rbp), %xmm10
    mulsd .neg_one(%rip), %xmm10
    
    mulsd %xmm10, %xmm11
    mulsd %xmm10, %xmm12
    mulsd %xmm10, %xmm13
    mulsd %xmm10, %xmm14
    mulsd %xmm10, %xmm15
    
    addsd %xmm11, %xmm0
    addsd %xmm12, %xmm1
    addsd %xmm13, %xmm2
    addsd %xmm14, %xmm3
    addsd %xmm15, %xmm4
    
    movsd -256(%rbp), %xmm10
    movsd -264(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd -360(%rbp), %xmm10
    movsd -320(%rbp), %xmm12
    subsd %xmm12, %xmm10
    mulsd %xmm11, %xmm10
    
    movsd -368(%rbp), %xmm11
    movsd -328(%rbp), %xmm12
    subsd %xmm12, %xmm11
    mulsd -256(%rbp), %xmm12
    movsd -264(%rbp), %xmm13
    mulsd -256(%rbp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    
    movsd -376(%rbp), %xmm12
    movsd -336(%rbp), %xmm13
    subsd %xmm13, %xmm12
    mulsd -256(%rbp), %xmm13
    movsd -264(%rbp), %xmm14
    mulsd -256(%rbp), %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm12
    
    movsd -384(%rbp), %xmm13
    movsd -344(%rbp), %xmm14
    subsd %xmm14, %xmm13
    mulsd -256(%rbp), %xmm14
    movsd -264(%rbp), %xmm15
    mulsd -256(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm13
    
    movsd -392(%rbp), %xmm14
    movsd -352(%rbp), %xmm15
    subsd %xmm15, %xmm14
    mulsd -256(%rbp), %xmm15
    movsd -264(%rbp), %xmm15
    mulsd -256(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm14
    
    divsd %xmm9, %xmm0
    divsd %xmm9, %xmm1
    divsd %xmm9, %xmm2
    divsd %xmm9, %xmm3
    divsd %xmm9, %xmm4
    
    jmp .L_store_flux
    
.L_hllc:
    movsd -256(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jnz .L_hllc_compute_qs
    
    movsd -400(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    movsd -416(%rbp), %xmm2
    movsd -424(%rbp), %xmm3
    movsd -432(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hllc_compute_qs:
    movsd -256(%rbp), %xmm8
    movsd -264(%rbp), %xmm9
    
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / 
    #      (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    
    movsd -192(%rbp), %xmm0
    subsd %xmm0, %xmm9
    movsd -264(%rbp), %xmm9
    subsd -192(%rbp), %xmm9
    
    movsd -184(%rbp), %xmm0
    mulsd %xmm0, %xmm9
    
    movsd -136(%rbp), %xmm0
    subsd %xmm0, %xmm8
    
    movsd -128(%rbp), %xmm0
    mulsd %xmm0, %xmm8
    
    movsd -192(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd -184(%rbp), %xmm1
    subsd %xmm1, %xmm9
    
    movsd -136(%rbp), %xmm0
    movsd -256(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm8
    
    movsd -160(%rbp), %xmm0
    movsd -216(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm0, %xmm9
    
    movsd -192(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd -184(%rbp), %xmm1
    movsd -136(%rbp), %xmm0
    movsd -256(%rbp), %xmm2
    subsd %xmm0, %xmm2
    mulsd -128(%rbp), %xmm2
    subsd %xmm2, %xmm1
    
    divsd %xmm1, %xmm9
    movsd %xmm9, -480(%rbp)
    
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd -256(%rbp), %xmm0
    subsd -136(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -480(%rbp), %xmm1
    subsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -488(%rbp)
    
    movsd -480(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .L_hllc_check_sr
    
    # qs >= 0: use L state with SL
    movsd -256(%rbp), %xmm10
    jmp .L_hllc_star
    
.L_hllc_check_sr:
    movsd -264(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .L_hllc_use_r
    
    # qs < 0 and SR >= 0: use R state with SR
    movsd -264(%rbp), %xmm10
    
    # Use R state
    movsd -192(%rbp), %xmm11
    movsd -184(%rbp), %xmm12
    movsd -200(%rbp), %xmm13
    movsd -208(%rbp), %xmm14
    movsd -280(%rbp), %xmm15
    
    movsd -440(%rbp), %xmm0
    movsd -448(%rbp), %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    movsd -472(%rbp), %xmm4
    
    jmp .L_hllc_final
    
.L_hllc_use_r:
    movsd -440(%rbp), %xmm0
    movsd -448(%rbp), %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    movsd -472(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hllc_star:
    movsd -136(%rbp), %xmm11
    movsd -128(%rbp), %xmm12
    movsd -144(%rbp), %xmm13
    movsd -152(%rbp), %xmm14
    movsd -272(%rbp), %xmm15
    
    movsd -400(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    movsd -416(%rbp), %xmm2
    movsd -424(%rbp), %xmm3
    movsd -432(%rbp), %xmm4
    
.L_hllc_final:
    # d = S - qs
    movsd %xmm10, %xmm5
    subsd -480(%rbp), %xmm5
    
    # Us = [rho_K*(S-u_K)/d, ..., E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d]
    movsd %xmm10, %xmm6
    subsd %xmm11, %xmm6
    movsd %xmm12, %xmm7
    mulsd %xmm6, %xmm7
    divsd %xmm5, %xmm7
    
    movsd %xmm7, %xmm6
    movsd -480(%rbp), %xmm8
    mulsd %xmm8, %xmm6
    movsd %xmm6, -496(%rbp)
    
    movsd %xmm7, %xmm6
    mulsd %xmm13, %xmm6
    movsd %xmm6, -504(%rbp)
    
    movsd %xmm7, %xmm6
    mulsd %xmm14, %xmm6
    movsd %xmm6, -512(%rbp)
    
    movsd %xmm15, %xmm6
    mulsd %xmm7, %xmm6
    movsd -488(%rbp), %xmm8
    movsd -480(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd -216(%rbp), %xmm9
    movsd %xmm11, %xmm9
    mulsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    divsd %xmm5, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -520(%rbp)
    
    # F = F_K + S*(Us - U_K)
    movsd %xmm10, %xmm9
    
    # F[0]
    movsd -496(%rbp), %xmm6
    movsd -320(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, %xmm0
    
    # F[1]
    movsd -496(%rbp), %xmm6
    movsd -328(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, %xmm1
    
    # F[2]
    movsd -504(%rbp), %xmm6
    movsd -336(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, %xmm2
    
    # F[3]
    movsd -512(%rbp), %xmm6
    movsd -344(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm6, %xmm3
    
    # F[4]
    movsd -520(%rbp), %xmm6
    movsd -352(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, %xmm4
    
.L_store_flux:
    mov %rbx, %rax
    imul $40, %rax
    
    movsd %xmm0, (%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    movsd %xmm2, 16(%r15,%rax)
    movsd %xmm3, 24(%r15,%rax)
    movsd %xmm4, 32(%r15,%rax)
    
    inc %rbx
    jmp .L_face_loop
    
.L_zero_flux:
    mov %rbx, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax)
    movsd %xmm0, 8(%r15,%rax)
    movsd %xmm0, 16(%r15,%rax)
    movsd %xmm0, 24(%r15,%rax)
    movsd %xmm0, 32(%r15,%rax)
    
    inc %rbx
    jmp .L_face_loop
    
.L_end_faces:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
