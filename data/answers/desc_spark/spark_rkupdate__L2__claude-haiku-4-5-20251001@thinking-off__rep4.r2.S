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
    
    # Arguments:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # 16(%rbp) = c3 (pointer on stack)
    # 24(%rbp) = smalldens (pointer on stack)
    # 32(%rbp) = smalle (pointer on stack)
    
    mov %rdi, %r12                # n
    mov %rsi, %r13                # s0
    mov %rdx, %r14                # s
    mov %rcx, %r15                # flux
    
    sub $128, %rsp                # Allocate space for locals
    
    # Save FP arguments
    movsd %xmm0, -8(%rbp)         # dt
    movsd %xmm1, -16(%rbp)        # dx
    movsd %xmm2, -24(%rbp)        # c1
    movsd %xmm3, -32(%rbp)        # c2
    
    # Load c3, smalldens, smalle from stack
    mov 16(%rbp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, -40(%rbp)        # c3
    
    mov 24(%rbp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, -48(%rbp)        # smalldens
    
    mov 32(%rbp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, -56(%rbp)        # smalle
    
    # Compute theta = c3 * dt
    movsd -40(%rbp), %xmm0
    movsd -8(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)        # theta
    
    # Compute 1/dx
    movq $0x3ff0000000000000, %rax # 1.0
    movq %rax, %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)        # 1/dx
    
    xor %r8d, %r8d                # i = 0
    
.Lcell_loop:
    cmp %r12, %r8
    jge .Lcell_loop_end
    
    # Calculate indices
    mov %r8, %rax
    imul $6, %rax                 # i*6 for s0/s indexing
    
    mov %r8, %rbx
    imul $5, %rbx                 # i*5 for flux indexing
    
    # Load s0 values
    movsd (%r13, %rax, 8), %xmm0  # rho0
    movsd 8(%r13, %rax, 8), %xmm1 # vx0
    movsd 16(%r13, %rax, 8), %xmm2 # vy0
    movsd 24(%r13, %rax, 8), %xmm3 # vz0
    movsd 32(%r13, %rax, 8), %xmm4 # q0
    
    movsd %xmm0, -80(%rbp)        # save rho0
    movsd %xmm1, -88(%rbp)        # save vx0
    movsd %xmm2, -96(%rbp)        # save vy0
    movsd %xmm3, -104(%rbp)       # save vz0
    movsd %xmm4, -112(%rbp)       # save q0
    
    # Load s values
    movsd (%r14, %rax, 8), %xmm5  # rhos
    movsd 8(%r14, %rax, 8), %xmm6 # vxs
    movsd 16(%r14, %rax, 8), %xmm7 # vys
    movsd 24(%r14, %rax, 8), %xmm8 # vzs
    movsd 32(%r14, %rax, 8), %xmm9 # qs
    
    movsd %xmm5, -120(%rbp)       # save rhos
    movsd %xmm6, -128(%rbp)       # save vxs
    
    # Load flux at face i (left)
    movsd (%r15, %rbx, 8), %xmm0  # F^-_mass
    movsd 8(%r15, %rbx, 8), %xmm1 # F^-_x
    movsd 16(%r15, %rbx, 8), %xmm2 # F^-_y
    movsd 24(%r15, %rbx, 8), %xmm3 # F^-_z
    movsd 32(%r15, %rbx, 8), %xmm4 # F^-_e
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -96(%rbp)
    movsd %xmm3, -104(%rbp)
    movsd %xmm4, -112(%rbp)
    
    # Load flux at face i+1 (right)
    mov %r8, %rcx
    inc %rcx
    imul $5, %rcx
    
    movsd (%r15, %rcx, 8), %xmm0  # F^+_mass
    movsd 8(%r15, %rcx, 8), %xmm1 # F^+_x
    movsd 16(%r15, %rcx, 8), %xmm2 # F^+_y
    movsd 24(%r15, %rcx, 8), %xmm3 # F^+_z
    movsd 32(%r15, %rcx, 8), %xmm4 # F^+_e
    
    # Compute DF = (F+ - F-) / dx
    subsd -80(%rbp), %xmm0
    subsd -88(%rbp), %xmm1
    subsd -96(%rbp), %xmm2
    subsd -104(%rbp), %xmm3
    subsd -112(%rbp), %xmm4
    
    movsd -72(%rbp), %xmm5        # 1/dx
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm2
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm4
    
    movsd %xmm0, -80(%rbp)        # DF_mass
    movsd %xmm1, -88(%rbp)        # DF_x
    movsd %xmm2, -96(%rbp)        # DF_y
    movsd %xmm3, -104(%rbp)       # DF_z
    movsd %xmm4, -112(%rbp)       # DF_e
    
    # Reload s0 and s values that were overwritten
    mov %r8, %rax
    imul $6, %rax
    
    movsd (%r13, %rax, 8), %xmm0  # rho0
    movsd 8(%r13, %rax, 8), %xmm1 # vx0
    movsd 16(%r13, %rax, 8), %xmm2 # vy0
    movsd 24(%r13, %rax, 8), %xmm3 # vz0
    movsd 32(%r13, %rax, 8), %xmm4 # q0
    
    movsd (%r14, %rax, 8), %xmm5  # rhos
    movsd 8(%r14, %rax, 8), %xmm6 # vxs
    movsd 16(%r14, %rax, 8), %xmm7 # vys
    movsd 24(%r14, %rax, 8), %xmm8 # vzs
    movsd 32(%r14, %rax, 8), %xmm9 # qs
    
    # Compute rho~ = c1*rho0 + c2*rhos - theta*DF_mass
    movsd -24(%rbp), %xmm10       # c1
    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11          # c1*rho0
    
    movsd -32(%rbp), %xmm10       # c2
    movsd %xmm5, %xmm12
    mulsd %xmm10, %xmm12          # c2*rhos
    addsd %xmm12, %xmm11
    
    movsd -64(%rbp), %xmm10       # theta
    movsd -80(%rbp), %xmm12       # DF_mass
    mulsd %xmm10, %xmm12
    subsd %xmm12, %xmm11          # rho~
    
    # rho+ = max(rho~, smalldens)
    movsd -48(%rbp), %xmm10       # smalldens
    maxsd %xmm10, %xmm11
    movsd %xmm11, -80(%rbp)       # rho+
    
    # Compute m~_x = c1*(rho0*vx0) + c2*(rhos*vxs) - theta*DF_x
    movsd -24(%rbp), %xmm10       # c1
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12           # rho0*vx0
    mulsd %xmm10, %xmm12
    
    movsd -32(%rbp), %xmm10       # c2
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13           # rhos*vxs
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    
    movsd -64(%rbp), %xmm10       # theta
    movsd -88(%rbp), %xmm13       # DF_x
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12          # m~_x
    
    # u+_x = m~_x / rho+
    divsd %xmm11, %xmm12
    movsd %xmm12, -88(%rbp)       # u+_x
    
    # Compute m~_y = c1*(rho0*vy0) + c2*(rhos*vys) - theta*DF_y
    movsd -24(%rbp), %xmm10       # c1
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12           # rho0*vy0
    mulsd %xmm10, %xmm12
    
    movsd -32(%rbp), %xmm10       # c2
    movsd %xmm5, %xmm13
    mulsd %xmm7, %xmm13           # rhos*vys
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    
    movsd -64(%rbp), %xmm10       # theta
    movsd -96(%rbp), %xmm13       # DF_y
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12          # m~_y
    
    # u+_y = m~_y / rho+
    divsd %xmm11, %xmm12
    movsd %xmm12, -96(%rbp)       # u+_y
    
    # Compute m~_z = c1*(rho0*vz0) + c2*(rhos*vzs) - theta*DF_z
    movsd -24(%rbp), %xmm10       # c1
    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12           # rho0*vz0
    mulsd %xmm10, %xmm12
    
    movsd -32(%rbp), %xmm10       # c2
    movsd %xmm5, %xmm13
    mulsd %xmm8, %xmm13           # rhos*vzs
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    
    movsd -64(%rbp), %xmm10       # theta
    movsd -104(%rbp), %xmm13      # DF_z
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12          # m~_z
    
    # u+_z = m~_z / rho+
    divsd %xmm11, %xmm12
    movsd %xmm12, -104(%rbp)      # u+_z
    
    # Compute E~ = c1*(rho0*q0) + c2*(rhos*qs) - theta*DF_e
    movsd -24(%rbp), %xmm10       # c1
    movsd %xmm0, %xmm12
    mulsd %xmm4, %xmm12           # rho0*q0
    mulsd %xmm10, %xmm12
    
    movsd -32(%rbp), %xmm10       # c2
    movsd %xmm5, %xmm13
    mulsd %xmm9, %xmm13           # rhos*qs
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    
    movsd -64(%rbp), %xmm10       # theta
    movsd -112(%rbp), %xmm13      # DF_e
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12          # E~
    
    # q+ = max(smalle, E~ / rho+)
    divsd %xmm11, %xmm12
    movsd -56(%rbp), %xmm10       # smalle
    maxsd %xmm10, %xmm12
    movsd %xmm12, -112(%rbp)      # q+
    
    # k+ = 0.5 * |u+|^2
    movsd -88(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movq $0x3fe0000000000000, %rcx # 0.5
    movq %rcx, %xmm1
    mulsd %xmm1, %xmm0
    
    # e+ = max(smalle, q+ - k+)
    movsd -112(%rbp), %xmm1
    subsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    
    # Store results in s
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
    
    movsd %xmm1, 40(%r14, %rax, 8)
    
    inc %r8
    jmp .Lcell_loop
    
.Lcell_loop_end:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
