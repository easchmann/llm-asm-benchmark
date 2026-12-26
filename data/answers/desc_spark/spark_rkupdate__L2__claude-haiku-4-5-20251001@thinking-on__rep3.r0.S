.globl spark_rkupdate
spark_rkupdate:
    # Arguments:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = s0
    mov %rdx, %r14          # r14 = s
    mov %rcx, %r15          # r15 = flux
    
    # Save FP parameters to stack
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute theta = c3 * dt
    movsd -40(%rbp), %xmm0
    mulsd -8(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)
    
    # Precompute 1/dx
    mov $1, %eax
    cvtsi2sd %eax, %xmm0
    divsd -16(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    
    xor %rbx, %rbx          # i = 0
    
.loop_i:
    cmp %r12, %rbx
    jge .done_loop
    
    # Compute indices: r8 = 6*i, r9 = 5*i, r10 = 5*(i+1)
    mov %rbx, %r8
    imul $6, %r8
    
    mov %rbx, %r9
    imul $5, %r9
    
    mov %rbx, %r10
    add $1, %r10
    imul $5, %r10
    
    # Load s0[6*i:6*i+5]
    movsd (%r13,%r8,8), %xmm0      # rho0
    movsd 8(%r13,%r8,8), %xmm1     # vx0
    movsd 16(%r13,%r8,8), %xmm2    # vy0
    movsd 24(%r13,%r8,8), %xmm3    # vz0
    movsd 32(%r13,%r8,8), %xmm4    # q0
    
    # Compute U^0 components: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0
    movsd %xmm0, -80(%rbp)         # U0[0] = rho0
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -88(%rbp)         # U0[1] = rho0*vx0
    
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -96(%rbp)         # U0[2] = rho0*vy0
    
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -104(%rbp)        # U0[3] = rho0*vz0
    
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, -112(%rbp)        # U0[4] = rho0*q0
    
    # Load s[6*i:6*i+5]
    movsd (%r14,%r8,8), %xmm0      # rhos
    movsd 8(%r14,%r8,8), %xmm1     # vxs
    movsd 16(%r14,%r8,8), %xmm2    # vys
    movsd 24(%r14,%r8,8), %xmm3    # vzs
    movsd 32(%r14,%r8,8), %xmm4    # qs
    
    # Compute U^s components: rhos, rhos*vxs, rhos*vys, rhos*vzs, rhos*qs
    movsd %xmm0, -120(%rbp)        # Us[0] = rhos
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -128(%rbp)        # Us[1] = rhos*vxs
    
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -136(%rbp)        # Us[2] = rhos*vys
    
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -144(%rbp)        # Us[3] = rhos*vzs
    
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, -152(%rbp)        # Us[4] = rhos*qs
    
    # Load and compute flux differences DF
    # DF[j] = (flux[5*(i+1)+j] - flux[5*i+j]) / dx
    
    movsd (%r15,%r9,8), %xmm0
    movsd (%r15,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    mulsd -72(%rbp), %xmm1
    movsd %xmm1, -160(%rbp)        # DF[0] (mass)
    
    movsd 8(%r15,%r9,8), %xmm0
    movsd 8(%r15,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    mulsd -72(%rbp), %xmm1
    movsd %xmm1, -168(%rbp)        # DF[1] (x-momentum)
    
    movsd 16(%r15,%r9,8), %xmm0
    movsd 16(%r15,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    mulsd -72(%rbp), %xmm1
    movsd %xmm1, -176(%rbp)        # DF[2] (y-momentum)
    
    movsd 24(%r15,%r9,8), %xmm0
    movsd 24(%r15,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    mulsd -72(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)        # DF[3] (z-momentum)
    
    movsd 32(%r15,%r9,8), %xmm0
    movsd 32(%r15,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    mulsd -72(%rbp), %xmm1
    movsd %xmm1, -192(%rbp)        # DF[4] (energy)
    
    # Compute U = c1*U^0 + c2*U^s - theta*DF for each component
    
    # U[0] = c1*rho0 + c2*rhos - theta*DF[0]
    movsd -24(%rbp), %xmm0         # c1
    mulsd -80(%rbp), %xmm0         # c1*rho0
    movsd -32(%rbp), %xmm1         # c2
    mulsd -120(%rbp), %xmm1        # c2*rhos
    addsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1         # theta
    mulsd -160(%rbp), %xmm1        # theta*DF[0]
    subsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)        # U[0] = rho~
    
    # U[1] = c1*U0[1] + c2*Us[1] - theta*DF[1]
    movsd -24(%rbp), %xmm0         # c1
    mulsd -88(%rbp), %xmm0         # c1*U0[1]
    movsd -32(%rbp), %xmm1         # c2
    mulsd -128(%rbp), %xmm1        # c2*Us[1]
    addsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1         # theta
    mulsd -168(%rbp), %xmm1        # theta*DF[1]
    subsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)        # U[1] = m~x
    
    # U[2] = c1*U0[2] + c2*Us[2] - theta*DF[2]
    movsd -24(%rbp), %xmm0         # c1
    mulsd -96(%rbp), %xmm0         # c1*U0[2]
    movsd -32(%rbp), %xmm1         # c2
    mulsd -136(%rbp), %xmm1        # c2*Us[2]
    addsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1         # theta
    mulsd -176(%rbp), %xmm1        # theta*DF[2]
    subsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)        # U[2] = m~y
    
    # U[3] = c1*U0[3] + c2*Us[3] - theta*DF[3]
    movsd -24(%rbp), %xmm0         # c1
    mulsd -104(%rbp), %xmm0        # c1*U0[3]
    movsd -32(%rbp), %xmm1         # c2
    mulsd -144(%rbp), %xmm1        # c2*Us[3]
    addsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1         # theta
    mulsd -184(%rbp), %xmm1        # theta*DF[3]
    subsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)        # U[3] = m~z
    
    # U[4] = c1*U0[4] + c2*Us[4] - theta*DF[4]
    movsd -24(%rbp), %xmm0         # c1
    mulsd -112(%rbp), %xmm0        # c1*U0[4]
    movsd -32(%rbp), %xmm1         # c2
    mulsd -152(%rbp), %xmm1        # c2*Us[4]
    addsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1         # theta
    mulsd -192(%rbp), %xmm1        # theta*DF[4]
    subsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)        # U[4] = E~
    
    # Extract and limit
    # rho+ = max(rho~, smalldens)
    movsd -200(%rbp), %xmm0        # rho~
    movsd -48(%rbp), %xmm1         # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)        # rho+
    
    # u+ = m~ / rho+
    movsd -208(%rbp), %xmm1        # m~x
    divsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)        # u+x
    
    movsd -216(%rbp), %xmm1        # m~y
    divsd %xmm0, %xmm1
    movsd %xmm1, -216(%rbp)        # u+y
    
    movsd -224(%rbp), %xmm1        # m~z
    divsd %xmm0, %xmm1
    movsd %xmm1, -224(%rbp)        # u+z
    
    # q+ = max(smalle, E~ / rho+)
    movsd -232(%rbp), %xmm2        # E~
    divsd %xmm0, %xmm2             # E~ / rho+
    movsd -56(%rbp), %xmm3         # smalle
    maxsd %xmm3, %xmm2
    movsd %xmm2, -232(%rbp)        # q+
    
    # k+ = 0.5 * (u+x^2 + u+y^2 + u+z^2)
    movsd -208(%rbp), %xmm1        # u+x
    mulsd %xmm1, %xmm1             # u+x^2
    movsd -216(%rbp), %xmm3        # u+y
    mulsd %xmm3, %xmm3             # u+y^2
    addsd %xmm3, %xmm1
    movsd -224(%rbp), %xmm3        # u+z
    mulsd %xmm3, %xmm3             # u+z^2
    addsd %xmm3, %xmm1
    
    mov $1, %eax
    cvtsi2sd %eax, %xmm3
    mov $2, %eax
    cvtsi2sd %eax, %xmm4
    divsd %xmm4, %xmm3             # 0.5
    mulsd %xmm3, %xmm1             # k+ = 0.5 * |u+|^2
    movsd %xmm1, -240(%rbp)        # k+
    
    # e+ = max(smalle, q+ - k+)
    movsd -232(%rbp), %xmm1        # q+
    subsd -240(%rbp), %xmm1        # q+ - k+
    movsd -56(%rbp), %xmm2         # smalle
    maxsd %xmm2, %xmm1             # e+ = max(smalle, q+ - k+)
    movsd %xmm1, -248(%rbp)        # e+
    
    # Write results to s[6*i:6*i+6]
    movsd -200(%rbp), %xmm0        # rho+
    movsd %xmm0, (%r14,%r8,8)
    
    movsd -208(%rbp), %xmm0        # u+x
    movsd %xmm0, 8(%r14,%r8,8)
    
    movsd -216(%rbp), %xmm0        # u+y
    movsd %xmm0, 16(%r14,%r8,8)
    
    movsd -224(%rbp), %xmm0        # u+z
    movsd %xmm0, 24(%r14,%r8,8)
    
    movsd -232(%rbp), %xmm0        # q+
    movsd %xmm0, 32(%r14,%r8,8)
    
    movsd -248(%rbp), %xmm0        # e+
    movsd %xmm0, 40(%r14,%r8,8)
    
    add $1, %rbx
    jmp .loop_i
    
.done_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
