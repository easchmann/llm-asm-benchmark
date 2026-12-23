.globl spark_rkupdate
.text
.align 16

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $192, %rsp
    
    mov %rdi, %r12                # n
    mov %rsi, %r13                # s0
    mov %rdx, %r14                # s  
    mov %rcx, %r15                # flux
    
    movsd %xmm0, -8(%rbp)         # dt
    movsd %xmm1, -16(%rbp)        # dx
    movsd %xmm2, -24(%rbp)        # c1
    movsd %xmm3, -32(%rbp)        # c2
    
    mov 16(%rbp), %r8
    movsd (%r8), %xmm0
    movsd %xmm0, -40(%rbp)        # c3
    
    mov 24(%rbp), %r8
    movsd (%r8), %xmm0
    movsd %xmm0, -48(%rbp)        # smalldens
    
    mov 32(%rbp), %r8
    movsd (%r8), %xmm0
    movsd %xmm0, -56(%rbp)        # smalle
    
    movsd -8(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)        # theta = c3*dt
    
    movsd $1.0, %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)        # 1/dx
    
    xor %r8d, %r8d                # i = 0
    
.Lcell_loop:
    cmp %r12, %r8
    jge .Lcell_loop_end
    
    mov %r8, %rax
    imul $6, %rax
    mov %rax, %r9
    
    # Load s0
    movsd (%r13, %r9, 8), %xmm0   # rho0
    movsd 8(%r13, %r9, 8), %xmm1  # vx0
    movsd 16(%r13, %r9, 8), %xmm2 # vy0
    movsd 24(%r13, %r9, 8), %xmm3 # vz0
    movsd 32(%r13, %r9, 8), %xmm4 # q0
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -96(%rbp)
    movsd %xmm3, -104(%rbp)
    movsd %xmm4, -112(%rbp)
    
    # Load s
    movsd (%r14, %r9, 8), %xmm5   # rhos
    movsd 8(%r14, %r9, 8), %xmm6  # vxs
    movsd 16(%r14, %r9, 8), %xmm7 # vys
    movsd 24(%r14, %r9, 8), %xmm8 # vzs
    movsd 32(%r14, %r9, 8), %xmm9 # qs
    
    movsd %xmm5, -120(%rbp)
    movsd %xmm6, -128(%rbp)
    movsd %xmm7, -136(%rbp)
    movsd %xmm8, -144(%rbp)
    movsd %xmm9, -152(%rbp)
    
    # Compute flux differences
    mov %r8, %rax
    imul $5, %rax
    mov %rax, %r10
    
    movsd (%r15, %r10, 8), %xmm0
    movsd 8(%r15, %r10, 8), %xmm1
    movsd 16(%r15, %r10, 8), %xmm2
    movsd 24(%r15, %r10, 8), %xmm3
    movsd 32(%r15, %r10, 8), %xmm4
    
    mov %r8, %rax
    inc %rax
    imul $5, %rax
    mov %rax, %r11
    
    subsd (%r15, %r11, 8), %xmm0
    negsd %xmm0
    subsd 8(%r15, %r11, 8), %xmm1
    negsd %xmm1
    subsd 16(%r15, %r11, 8), %xmm2
    negsd %xmm2
    subsd 24(%r15, %r11, 8), %xmm3
    negsd %xmm3
    subsd 32(%r15, %r11, 8), %xmm4
    negsd %xmm4
    
    movsd -72(%rbp), %xmm5
    
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm2
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm4
    
    movsd %xmm0, -160(%rbp)
    movsd %xmm1, -168(%rbp)
    movsd %xmm2, -176(%rbp)
    movsd %xmm3, -184(%rbp)
    movsd %xmm4, -192(%rbp)
    
    # Compute U^0 (conservative from s0)
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -80(%rbp)        # U0_rho
    movsd -88(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)        # U0_ux
    movsd -96(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -96(%rbp)        # U0_uy
    movsd -104(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -104(%rbp)       # U0_uz
    movsd -112(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -112(%rbp)       # U0_e
    
    # Compute rho+ = max(rho~, smalldens) where rho~ = c1*rho0 + c2*rhos - theta*DF_mass
    movsd -24(%rbp), %xmm1
    movsd -80(%rbp), %xmm0
    mulsd %xmm1, %xmm0            # c1 * rho0
    
    movsd -32(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    mulsd %xmm1, %xmm2            # c2 * rhos
    addsd %xmm2, %xmm0
    
    movsd -64(%rbp), %xmm1
    movsd -160(%rbp), %xmm2
    mulsd %xmm1, %xmm2            # theta * DF_mass
    subsd %xmm2, %xmm0            # rho~
    
    movsd -48(%rbp), %xmm1
    cmpsd %xmm1, %xmm0
    cmovbsd %xmm1, %xmm0          # rho+ = max(rho~, smalldens)
    movsd %xmm0, -80(%rbp)        # rho+
    
    # Compute m+ components
    # m~_x = c1*(rho0*vx0) + c2*(rhos*vxs) - theta*DF_x
    movsd -24(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd -32(%rbp), %xmm1
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm2
    
    movsd -64(%rbp), %xmm1
    movsd -168(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm2            # m~_x
    
    movsd -80(%rbp), %xmm3
    divsd %xmm3, %xmm2            # u+_x
    movsd %xmm2, -88(%rbp)
    
    # m~_y
    movsd -24(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd -32(%rbp), %xmm1
    movsd -120(%rbp), %xmm4
    movsd -136(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm2
    
    movsd -64(%rbp), %xmm1
    movsd -176(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm2
    
    divsd %xmm3, %xmm2
    movsd %xmm2, -96(%rbp)        # u+_y
    
    # m~_z
    movsd -24(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd -32(%rbp), %xmm1
    movsd -120(%rbp), %xmm4
    movsd -144(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm2
    
    movsd -64(%rbp), %xmm1
    movsd -184(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm2
    
    divsd %xmm3, %xmm2
    movsd %xmm2, -104(%rbp)       # u+_z
    
    # q+ = max(smalle, E~ / rho+) where E~ = c1*(rho0*q0) + c2*(rhos*qs) - theta*DF_e
    movsd -24(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd -32(%rbp), %xmm1
    movsd -120(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm2
    
    movsd -64(%rbp), %xmm1
    movsd -192(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm2            # E~
    
    divsd %xmm3, %xmm2            # E~ / rho+
    movsd -56(%rbp), %xmm1
    cmpsd %xmm1, %xmm2
    cmovbsd %xmm1, %xmm2          # q+ = max(smalle, E~/rho+)
    movsd %xmm2, -112(%rbp)       # q+
    
    # k+ = 0.5 * |u+|^2
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm1
    
    # e+ = max(smalle, q+ - k+)
    movsd -112(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd -56(%rbp), %xmm1
    cmpsd %xmm1, %xmm2
    cmovbsd %xmm1, %xmm2          # e+
    
    # Store result
    mov %r8, %rax
    imul $6, %rax
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, (%r14, %rax, 8)
    
    movsd -88(%rbp), %xmm0
    movsd %xmm0, 8(%r14, %rax, 8)
    
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 16(%r14, %rax, 8)
    
    movsd -104(%rbp), %xmm0
    movsd %xmm0, 24(%r14, %rax, 8)
    
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 32(%r14, %rax, 8)
    
    movsd %xmm2, 40(%r14, %rax, 8)
    
    inc %r8
    jmp .Lcell_loop
    
.Lcell_loop_end:
    add $192, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
