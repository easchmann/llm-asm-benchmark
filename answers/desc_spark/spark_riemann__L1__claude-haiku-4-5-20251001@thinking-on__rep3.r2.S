.section .rodata
.align 8
.half: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    # Parameters: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    movsd %xmm0, -8(%rbp)
    mov %r8, -16(%rbp)
    mov %rsi, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    mov %r9, -48(%rbp)
    mov %rdi, -56(%rbp)
    
    xor %r10, %r10
    
.L_loop_face:
    cmp %r10d, %edi
    jge .L_exit
    
    # Load L state from qp[7*f + v]
    mov %r10d, %eax
    imul $7, %eax
    mov -32(%rbp), %rcx
    
    movsd (%rcx,%rax,8), %xmm1
    movsd 8(%rcx,%rax,8), %xmm2
    movsd 16(%rcx,%rax,8), %xmm3
    movsd 24(%rcx,%rax,8), %xmm4
    movsd 32(%rcx,%rax,8), %xmm5
    movsd 40(%rcx,%rax,8), %xmm6
    movsd 48(%rcx,%rax,8), %xmm7
    
    movsd %xmm1, -64(%rbp)
    movsd %xmm2, -72(%rbp)
    movsd %xmm3, -80(%rbp)
    movsd %xmm4, -88(%rbp)
    movsd %xmm5, -96(%rbp)
    movsd %xmm6, -104(%rbp)
    movsd %xmm7, -112(%rbp)
    
    # Load R state from qm[7*(f+1) + v]
    mov %r10d, %eax
    add $1, %eax
    imul $7, %eax
    mov -24(%rbp), %rcx
    
    movsd (%rcx,%rax,8), %xmm1
    movsd 8(%rcx,%rax,8), %xmm2
    movsd 16(%rcx,%rax,8), %xmm3
    movsd 24(%rcx,%rax,8), %xmm4
    movsd 32(%rcx,%rax,8), %xmm5
    movsd 40(%rcx,%rax,8), %xmm6
    movsd 48(%rcx,%rax,8), %xmm7
    
    movsd %xmm1, -120(%rbp)
    movsd %xmm2, -128(%rbp)
    movsd %xmm3, -136(%rbp)
    movsd %xmm4, -144(%rbp)
    movsd %xmm5, -152(%rbp)
    movsd %xmm6, -160(%rbp)
    movsd %xmm7, -168(%rbp)
    
    # Check for tiny values
    movsd -8(%rbp), %xmm0
    
    movsd -64(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_zero_flux
    movsd -120(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_zero_flux
    movsd -96(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_zero_flux
    movsd -152(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jb .L_zero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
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
    
    # Compute SL and SR
    movsd -72(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    # Compute E_L and E_R
    movsd -72(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -128(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -136(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0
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
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -80(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -88(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -208(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -136(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -144(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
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
    
    mov -40(%rbp), %rax
    mov %r10d, %ecx
    mov (%rax,%rcx,8), %rax
    test %rax, %rax
    jnz .L_hlle
    
    mov %r10d, %ecx
    add $1, %ecx
    mov -40(%rbp), %rax
    mov (%rax,%rcx,8), %rax
    test %rax, %rax
    jnz .L_hlle
    
.L_hllc:
    movsd -192(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_hllc_else
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd -256(%rbp), %xmm4
    jmp .L_store
    
.L_hllc_else:
    movsd -120(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    mulsd -128(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -304(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    movsd -72(%rbp), %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, %xmm4
    movsd %xmm1, %xmm3
    mulsd -72(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -312(%rbp)
    
    movsd -304(%rbp), %xmm0
    movsd -312(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -192(%rbp), %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd -320(%rbp), %xmm0
    movsd -328(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    
    movsd -64(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -336(%rbp), %xmm0
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)
    
    movsd -336(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_hllc_check_sr
    
    movsd -192(%rbp), %xmm10
    jmp .L_hllc_compute_l
    
.L_hllc_check_sr:
    movsd -200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_store_fr
    
    movsd -200(%rbp), %xmm10
    jmp .L_hllc_compute_r
    
.L_store_fr:
    movsd -264(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    movsd -296(%rbp), %xmm4
    jmp .L_store
    
.L_hllc_compute_l:
    movsd %xmm10, %xmm11
    movsd -336(%rbp), %xmm12
    subsd %xmm12, %xmm11
    
    movsd %xmm10, %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -352(%rbp)
    
    movsd -352(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -368(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -376(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -344(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -96(%rbp), %xmm1
    movsd -72(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -384(%rbp)
    
    movsd -224(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -232(%rbp), %xmm1
    movsd -360(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    movsd -72(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -240(%rbp), %xmm2
    movsd -368(%rbp), %xmm3
    movsd -64(%rbp), %xmm4
    movsd -80(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm10, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -248(%rbp), %xmm3
    movsd -376(%rbp), %xmm4
    movsd -64(%rbp), %xmm5
    movsd -88(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    subsd %xmm6, %xmm4
    movsd %xmm10, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    movsd -256(%rbp), %xmm4
    movsd -384(%rbp), %xmm5
    movsd -208(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    jmp .L_store
    
.L_hllc_compute_r:
    movsd %xmm10, %xmm11
    movsd -336(%rbp), %xmm12
    subsd %xmm12, %xmm11
    
    movsd %xmm10, %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -392(%rbp)
    
    movsd -392(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -408(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -416(%rbp)
    
    movsd %xmm10, %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -344(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -152(%rbp), %xmm1
    movsd -128(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -424(%rbp)
    
    movsd -264(%rbp), %xmm0
    movsd -392(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -272(%rbp), %xmm1
    movsd -400(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -280(%rbp), %xmm2
    movsd -408(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    movsd -136(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm10, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -288(%rbp), %xmm3
    movsd -416(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    movsd -144(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    subsd %xmm6, %xmm4
    movsd %xmm10, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    movsd -296(%rbp), %xmm4
    movsd -424(%rbp), %xmm5
    movsd -216(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    jmp .L_store
    
.L_hlle:
    movsd -192(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_hlle_check_sr
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd -256(%rbp), %xmm4
    jmp .L_store
    
.L_hlle_check_sr:
    movsd -200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .L_hlle_general
    
    movsd -264(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    movsd -296(%rbp), %xmm4
    jmp .L_store
    
.L_hlle_general:
    movsd -200(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -432(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -440(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -224(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -432(%rbp), %xmm1
    divsd %xmm1, %xmm0
    
    movsd -200(%rbp), %xmm1
    movsd -232(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -192(%rbp), %xmm2
    movsd -272(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -440(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd -64(%rbp), %xmm3
    movsd -72(%rbp), %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm1
    movsd -432(%rbp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd -200(%rbp), %xmm2
    movsd -240(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -192(%rbp), %xmm3
    movsd -280(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -440(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    movsd -136(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    movsd -64(%rbp), %xmm4
    movsd -80(%rbp), %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm2
    movsd -432(%rbp), %xmm3
    divsd %xmm3, %xmm2
    
    movsd -200(%rbp), %xmm3
    movsd -248(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -192(%rbp), %xmm4
    movsd -288(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    movsd -440(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    movsd -144(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -64(%rbp), %xmm5
    movsd -88(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm3
    movsd -432(%rbp), %xmm4
    divsd %xmm4, %xmm3
    
    movsd -200(%rbp), %xmm4
    movsd -256(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    movsd -192(%rbp), %xmm5
    movsd -296(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm4
    movsd -440(%rbp), %xmm5
    movsd -216(%rbp), %xmm6
    movsd -208(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd -432(%rbp), %xmm5
    divsd %xmm5, %xmm4
    
.L_store:
    mov $5, %rax
    imul %r10d, %eax
    mov -48(%rbp), %rcx
    
    movsd %xmm0, (%rcx,%rax,8)
    movsd %xmm1, 8(%rcx,%rax,8)
    movsd %xmm2, 16(%rcx,%rax,8)
    movsd %xmm3, 24(%rcx,%rax,8)
    movsd %xmm4, 32(%rcx,%rax,8)
    
    inc %r10
    jmp .L_loop_face
    
.L_zero_flux:
    mov $5, %rax
    imul %r10d, %eax
    mov -48(%rbp), %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd %xmm0, 8(%rcx,%rax,8)
    movsd %xmm0, 16(%rcx,%rax,8)
    movsd %xmm0, 24(%rcx,%rax,8)
    movsd %xmm0, 32(%rcx,%rax,8)
    
    inc %r10
    jmp .L_loop_face
    
.L_exit:
    mov %rbp, %rsp
    pop %rbp
    ret
