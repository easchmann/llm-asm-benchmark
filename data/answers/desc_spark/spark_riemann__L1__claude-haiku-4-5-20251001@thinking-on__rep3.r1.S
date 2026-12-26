.section .rodata
.align 8
.half: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Parameters: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    # Stack layout (relative to rbp):
    # -8: tiny, -16: hybrid, -24: qm, -32: qp, -40: shock, -48: flux, -56: n
    # -64 to -112: L state (rho, u, v, w, p, gamma, re)
    # -120 to -168: R state
    # -176: c_L, -184: c_R, -192: SL, -200: SR
    # -208 to -232: E_L, E_R, U_L(5), U_R(5), F_L(5), F_R(5) and temps
    
    movsd %xmm0, -8(%rbp)
    mov %r8, -16(%rbp)
    mov %rsi, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    mov %r9, -48(%rbp)
    mov %rdi, -56(%rbp)
    
    xor %r8, %r8
    
.L_face_loop:
    cmp %r8, %rdi
    jge .L_end_loop
    
    # Load L state from qp[7*f to 7*f+7)
    mov $7, %rax
    imul %r8, %rax
    
    movsd (%rdx,%rax,8), %xmm0
    movsd 8(%rdx,%rax,8), %xmm1
    movsd 16(%rdx,%rax,8), %xmm2
    movsd 24(%rdx,%rax,8), %xmm3
    movsd 32(%rdx,%rax,8), %xmm4
    movsd 40(%rdx,%rax,8), %xmm5
    movsd 48(%rdx,%rax,8), %xmm6
    
    movsd %xmm0, -64(%rbp)
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -80(%rbp)
    movsd %xmm3, -88(%rbp)
    movsd %xmm4, -96(%rbp)
    movsd %xmm5, -104(%rbp)
    movsd %xmm6, -112(%rbp)
    
    # Load R state from qm[7*(f+1) to 7*(f+2))
    mov $7, %rax
    imul %r8, %rax
    add $7, %rax
    
    movsd (%rsi,%rax,8), %xmm0
    movsd 8(%rsi,%rax,8), %xmm1
    movsd 16(%rsi,%rax,8), %xmm2
    movsd 24(%rsi,%rax,8), %xmm3
    movsd 32(%rsi,%rax,8), %xmm4
    movsd 40(%rsi,%rax,8), %xmm5
    movsd 48(%rsi,%rax,8), %xmm6
    
    movsd %xmm0, -120(%rbp)
    movsd %xmm1, -128(%rbp)
    movsd %xmm2, -136(%rbp)
    movsd %xmm3, -144(%rbp)
    movsd %xmm4, -152(%rbp)
    movsd %xmm5, -160(%rbp)
    movsd %xmm6, -168(%rbp)
    
    # Check for tiny values
    movsd -8(%rbp), %xmm7
    
    movsd -64(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
    movsd -120(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
    movsd -96(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
    movsd -152(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb .L_zero_flux
    
    # Compute sound speeds
    movsd -104(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -64(%rbp), %xmm0
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -160(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -120(%rbp), %xmm0
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -184(%rbp)
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd -72(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    subsd %xmm2, %xmm1
    
    minsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd -72(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    maxsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    # Compute E_L
    movsd -72(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    # Compute E_R
    movsd -128(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    # Compute F_L and F_R
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -224(%rbp)
    
    movsd %xmm0, %xmm2
    movsd -72(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -232(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)
    
    movsd -208(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    # Compute F_R
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp)
    
    movsd %xmm0, %xmm2
    movsd -128(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -272(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -280(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)
    
    # Choose solver
    mov -16(%rbp), %rax
    test %rax, %rax
    jz .L_hllc
    
    mov %r8, %rax
    mov (%rcx,%rax,8), %rax
    test %rax, %rax
    jnz .L_hlle
    
    mov %r8, %rax
    mov 8(%rcx,%rax,8), %rax
    test %rax, %rax
    jz .L_hllc
    
.L_hlle:
    movsd -192(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja .L_hlle_check_sr
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd -256(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hlle_check_sr:
    movsd -200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_hlle_general
    
    movsd -264(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    movsd -296(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hlle_general:
    movsd -192(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    subsd %xmm0, %xmm1
    
    movsd -224(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -232(%rbp), %xmm3
    movsd -200(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd -240(%rbp), %xmm4
    movsd -200(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    
    movsd -248(%rbp), %xmm5
    movsd -200(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -256(%rbp), %xmm6
    movsd -200(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd -264(%rbp), %xmm7
    movsd -192(%rbp), %xmm10
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm2
    
    movsd -272(%rbp), %xmm7
    movsd -192(%rbp), %xmm10
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm3
    
    movsd -280(%rbp), %xmm7
    movsd -192(%rbp), %xmm10
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm4
    
    movsd -288(%rbp), %xmm7
    movsd -192(%rbp), %xmm10
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm5
    
    movsd -296(%rbp), %xmm7
    movsd -192(%rbp), %xmm10
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm6
    
    movsd -192(%rbp), %xmm7
    movsd -200(%rbp), %xmm10
    mulsd %xmm7, %xmm10
    
    movsd -120(%rbp), %xmm7
    movsd -64(%rbp), %xmm11
    subsd %xmm11, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm2
    divsd %xmm1, %xmm2
    
    movsd -128(%rbp), %xmm7
    movsd -72(%rbp), %xmm11
    subsd %xmm11, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm3
    divsd %xmm1, %xmm3
    
    movsd -136(%rbp), %xmm7
    movsd -80(%rbp), %xmm11
    subsd %xmm11, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm4
    divsd %xmm1, %xmm4
    
    movsd -144(%rbp), %xmm7
    movsd -88(%rbp), %xmm11
    subsd %xmm11, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm5
    divsd %xmm1, %xmm5
    
    movsd -216(%rbp), %xmm7
    movsd -208(%rbp), %xmm11
    subsd %xmm11, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm6
    divsd %xmm1, %xmm6
    
    jmp .L_store_flux
    
.L_hllc:
    movsd -192(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja .L_store_fl
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd -256(%rbp), %xmm4
    jmp .L_store_flux
    
.L_store_fl:
    movsd -200(%rbp), %xmm10
    movsd -192(%rbp), %xmm11
    movsd -128(%rbp), %xmm12
    movsd -120(%rbp), %xmm13
    movsd -152(%rbp), %xmm14
    
    subsd %xmm12, %xmm10
    mulsd %xmm13, %xmm10
    
    movsd -120(%rbp), %xmm13
    subsd %xmm12, %xmm10
    
    movsd -192(%rbp), %xmm12
    movsd -72(%rbp), %xmm13
    subsd %xmm13, %xmm12
    movsd -64(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd -128(%rbp), %xmm13
    movsd -200(%rbp), %xmm15
    subsd %xmm13, %xmm15
    movsd -120(%rbp), %xmm13
    mulsd %xmm13, %xmm15
    subsd %xmm15, %xmm12
    
    movsd -96(%rbp), %xmm13
    movsd -152(%rbp), %xmm15
    subsd %xmm15, %xmm13
    addsd %xmm13, %xmm10
    
    movsd -128(%rbp), %xmm13
    movsd -200(%rbp), %xmm15
    subsd %xmm13, %xmm15
    movsd -120(%rbp), %xmm13
    mulsd %xmm13, %xmm15
    movsd -72(%rbp), %xmm13
    movsd -192(%rbp), %xmm1
    subsd %xmm13, %xmm1
    movsd -64(%rbp), %xmm13
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm15
    
    divsd %xmm12, %xmm10
    movsd %xmm10, -304(%rbp)
    
    movsd -192(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -304(%rbp), %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)
    
    movsd -304(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja .L_check_sr_hllc
    
    movsd -192(%rbp), %xmm10
    jmp .L_hllc_compute
    
.L_check_sr_hllc:
    movsd -200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_store_fr
    
    movsd -200(%rbp), %xmm10
    jmp .L_hllc_compute_r
    
.L_store_fr:
    movsd -264(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    movsd -296(%rbp), %xmm4
    jmp .L_store_flux
    
.L_hllc_compute_r:
    movsd -128(%rbp), %xmm11
    movsd -120(%rbp), %xmm12
    movsd -136(%rbp), %xmm13
    movsd -144(%rbp), %xmm14
    movsd -216(%rbp), %xmm15
    
    movsd -264(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    movsd -296(%rbp), %xmm4
    jmp .L_hllc_final
    
.L_hllc_compute:
    movsd -72(%rbp), %xmm11
    movsd -64(%rbp), %xmm12
    movsd -80(%rbp), %xmm13
    movsd -88(%rbp), %xmm14
    movsd -208(%rbp), %xmm15
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd -256(%rbp), %xmm4
    
.L_hllc_final:
    movsd %xmm10, %xmm5
    movsd -304(%rbp), %xmm6
    subsd %xmm6, %xmm5
    
    movsd %xmm10, %xmm6
    subsd %xmm11, %xmm6
    movsd %xmm12, %xmm7
    mulsd %xmm6, %xmm7
    divsd %xmm5, %xmm7
    
    movsd %xmm7, %xmm6
    movsd -304(%rbp), %xmm8
    mulsd %xmm8, %xmm6
    
    movsd %xmm7, %xmm8
    mulsd %xmm13, %xmm8
    
    movsd %xmm7, %xmm9
    mulsd %xmm14, %xmm9
    
    movsd %xmm15, %xmm8
    mulsd %xmm7, %xmm8
    movsd -312(%rbp), %xmm9
    movsd -304(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -152(%rbp), %xmm10
    movsd %xmm11, %xmm10
    mulsd %xmm10, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm5, %xmm9
    addsd %xmm9, %xmm8
    
    movsd %xmm10, %xmm9
    
    movsd %xmm6, %xmm10
    subsd -64(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm0, %xmm10
    movsd %xmm10, %xmm0
    
    movsd -328(%rbp), %xmm10
    subsd -72(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm1, %xmm10
    movsd %xmm10, %xmm1
    
    movsd -336(%rbp), %xmm10
    subsd -80(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm2, %xmm10
    movsd %xmm10, %xmm2
    
    movsd -344(%rbp), %xmm10
    subsd -88(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm3, %xmm10
    movsd %xmm10, %xmm3
    
    movsd %xmm8, %xmm10
    subsd -352(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, %xmm4
    
.L_store_flux:
    mov $5, %rax
    imul %r8, %rax
    mov -48(%rbp), %rcx
    
    movsd %xmm0, (%rcx,%rax,8)
    movsd %xmm1, 8(%rcx,%rax,8)
    movsd %xmm2, 16(%rcx,%rax,8)
    movsd %xmm3, 24(%rcx,%rax,8)
    movsd %xmm4, 32(%rcx,%rax,8)
    
    inc %r8
    jmp .L_face_loop
    
.L_zero_flux:
    mov $5, %rax
    imul %r8, %rax
    mov -48(%rbp), %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd %xmm0, 8(%rcx,%rax,8)
    movsd %xmm0, 16(%rcx,%rax,8)
    movsd %xmm0, 24(%rcx,%rax,8)
    movsd %xmm0, 32(%rcx,%rax,8)
    
    inc %r8
    jmp .L_face_loop
    
.L_end_loop:
    mov %rbp, %rsp
    pop %rbp
    ret
