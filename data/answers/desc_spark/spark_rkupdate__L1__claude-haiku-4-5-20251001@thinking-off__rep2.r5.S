.section .text
.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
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
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # s0
    mov %rdx, %r14           # s
    mov %rcx, %r15           # flux
    
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    movsd %xmm4, -40(%rbp)   # c3
    movsd %xmm5, -48(%rbp)   # smalldens
    movsd %xmm6, -56(%rbp)   # smalle
    
    xor %r8, %r8             # i = 0
    
.loop_i:
    cmp %r12, %r8
    jge .return
    
    mov %r8, %rax
    imul $48, %rax           # offset for state arrays (6 doubles * 8 bytes)
    
    # Load s0[i]
    movsd (%r13, %rax), %xmm0      # rho0
    movsd 8(%r13, %rax), %xmm1     # vx0
    movsd 16(%r13, %rax), %xmm2    # vy0
    movsd 24(%r13, %rax), %xmm3    # vz0
    movsd 32(%r13, %rax), %xmm4    # E0
    
    # Save s0 values
    movsd %xmm0, -64(%rbp)   # rho0
    movsd %xmm1, -72(%rbp)   # vx0
    movsd %xmm2, -80(%rbp)   # vy0
    
    # Load s[i]
    movsd (%r14, %rax), %xmm5      # rho
    movsd 8(%r14, %rax), %xmm6     # vx
    movsd 16(%r14, %rax), %xmm7    # vy
    
    # Save s values and other s0 values on stack (using more space)
    movsd %xmm3, -88(%rbp)   # vz0
    movsd %xmm4, -96(%rbp)   # E0
    movsd %xmm5, -104(%rbp)  # rho
    movsd %xmm6, -112(%rbp)  # vx
    movsd %xmm7, -120(%rbp)  # vy
    
    movsd 24(%r14, %rax), %xmm8    # vz
    movsd 32(%r14, %rax), %xmm9    # E
    movsd %xmm8, -128(%rbp)  # vz
    
    # Compute flux indices
    mov %r8, %rbx
    imul $40, %rbx           # i * 40 (5 components * 8 bytes)
    mov %r8, %rcx
    add $1, %rcx
    imul $40, %rcx           # (i+1) * 40
    
    # W[0] = c1*rho0 + c2*rho + c3*(-(dt/dx)*(flux[i+1][0] - flux[i][0]))
    movsd -64(%rbp), %xmm0   # rho0
    mulsd -24(%rbp), %xmm0   # c1 * rho0
    
    movsd -104(%rbp), %xmm1  # rho
    mulsd -32(%rbp), %xmm1   # c2 * rho
    addsd %xmm1, %xmm0
    
    movsd (%r15, %rcx), %xmm1       # flux[i+1][0]
    subsd (%r15, %rbx), %xmm1       # flux[i+1][0] - flux[i][0]
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2          # dt/dx
    mulsd -40(%rbp), %xmm2          # c3 * (dt/dx)
    mulsd %xmm1, %xmm2              # scale flux diff
    xorpd %xmm10, %xmm10
    subsd %xmm2, %xmm10             # negate
    addsd %xmm10, %xmm0
    movsd %xmm0, -64(%rbp)   # W[0]
    
    # W[1] = c1*rho0*vx0 + c2*rho*vx + c3*(-(dt/dx)*(flux[i+1][1] - flux[i][1]))
    movsd -64(%rbp), %xmm0   # rho0
    movsd -72(%rbp), %xmm1   # vx0
    mulsd %xmm0, %xmm1      # rho0 * vx0
    mulsd -24(%rbp), %xmm1   # c1 * rho0 * vx0
    
    movsd -104(%rbp), %xmm2  # rho
    movsd -112(%rbp), %xmm3  # vx
    mulsd %xmm2, %xmm3      # rho * vx
    mulsd -32(%rbp), %xmm3   # c2 * rho * vx
    addsd %xmm3, %xmm1
    
    movsd 8(%r15, %rcx), %xmm0      # flux[i+1][1]
    subsd 8(%r15, %rbx), %xmm0      # flux[i+1][1] - flux[i][1]
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2
    mulsd -40(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    xorpd %xmm10, %xmm10
    subsd %xmm2, %xmm10
    addsd %xmm10, %xmm1
    movsd %xmm1, -72(%rbp)   # W[1]
    
    # W[2] = c1*rho0*vy0 + c2*rho*vy + c3*(-(dt/dx)*(flux[i+1][2] - flux[i][2]))
    movsd -64(%rbp), %xmm0   # rho0
    movsd -80(%rbp), %xmm1   # vy0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    movsd 16(%r15, %rcx), %xmm0
    subsd 16(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2
    mulsd -40(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    xorpd %xmm10, %xmm10
    subsd %xmm2, %xmm10
    addsd %xmm10, %xmm1
    movsd %xmm1, -80(%rbp)   # W[2]
    
    # W[3] = c1*rho0*vz0 + c2*rho*vz + c3*(-(dt/dx)*(flux[i+1][3] - flux[i][3]))
    movsd -64(%rbp), %xmm0   # rho0
    movsd -88(%rbp), %xmm1   # vz0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd -128(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    movsd 24(%r15, %rcx), %xmm0
    subsd 24(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2
    mulsd -40(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    xorpd %xmm10, %xmm10
    subsd %xmm2, %xmm10
    addsd %xmm10, %xmm1
    movsd %xmm1, -88(%rbp)   # W[3]
    
    # W[4] = c1*rho0*E0 + c2*rho*E + c3*(-(dt/dx)*(flux[i+1][4] - flux[i][4]))
    movsd -64(%rbp), %xmm0   # rho0
    movsd -96(%rbp), %xmm1   # E0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd 32(%r14, %rax), %xmm3  # E from s[i]
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    movsd 32(%r15, %rcx), %xmm0
    subsd 32(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2
    mulsd -40(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    xorpd %xmm10, %xmm10
    subsd %xmm2, %xmm10
    addsd %xmm10, %xmm1
    movsd %xmm1, -96(%rbp)   # W[4]
    
    # rho' = max(W[0], smalldens)
    movsd -64(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)  # rho'
    
    # vx' = W[1]/rho'
    movsd -72(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)  # vx'
    
    # vy' = W[2]/rho'
    movsd -80(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, -120(%rbp)  # vy'
    
    # vz' = W[3]/rho'
    movsd -88(%rbp), %xmm3
    divsd %xmm0, %xmm3
    movsd %xmm3, -128(%rbp)  # vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd -96(%rbp), %xmm4
    divsd %xmm0, %xmm4
    movsd -56(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, -96(%rbp)   # E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd -112(%rbp), %xmm1  # vx'
    mulsd %xmm1, %xmm1      # vx'^2
    
    movsd -120(%rbp), %xmm2  # vy'
    mulsd %xmm2, %xmm2      # vy'^2
    addsd %xmm1, %xmm2
    
    movsd -128(%rbp), %xmm3  # vz'
    mulsd %xmm3, %xmm3      # vz'^2
    addsd %xmm2, %xmm3      # vx'^2 + vy'^2 + vz'^2
    
    # Divide by 2.0 (0.5 * sum_of_squares)
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6      # multiply by 2
    divsd %xmm6, %xmm3      # divide sum by 2
    
    movsd -96(%rbp), %xmm4   # E'
    subsd %xmm3, %xmm4      # E' - 0.5*(vx'^2 + vy'^2 + vz'^2)
    
    movsd -56(%rbp), %xmm5   # smalle
    maxsd %xmm5, %xmm4
    movsd %xmm4, -88(%rbp)   # e'
    
    # Write back s[i] = (rho', vx', vy', vz', E', e')
    mov %r8, %rax
    imul $48, %rax
    
    movsd -104(%rbp), %xmm0
    movsd %xmm0, (%r14, %rax)       # rho'
    
    movsd -112(%rbp), %xmm1
    movsd %xmm1, 8(%r14, %rax)      # vx'
    
    movsd -120(%rbp), %xmm2
    movsd %xmm2, 16(%r14, %rax)     # vy'
    
    movsd -128(%rbp), %xmm3
    movsd %xmm3, 24(%r14, %rax)     # vz'
    
    movsd -96(%rbp), %xmm4
    movsd %xmm4, 32(%r14, %rax)     # E'
    
    movsd -88(%rbp), %xmm5
    movsd %xmm5, 40(%r14, %rax)     # e'
    
    inc %r8
    jmp .loop_i
    
.return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $80, %rsp
    pop %rbp
    ret
