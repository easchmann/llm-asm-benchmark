.globl spark_rkupdate
.align 16
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V x86-64):
    # rdi: n
    # rsi: s0
    # rdx: s
    # rcx: flux
    # xmm0: dt
    # xmm1: dx
    # xmm2: c1
    # xmm3: c2
    # xmm4: c3
    # xmm5: smalldens
    # xmm6: smalle
    
    # Precompute -c3*(dt/dx)
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7              # dt/dx
    mulsd %xmm4, %xmm7              # c3*(dt/dx)
    
    # Create -1.0 to negate
    movsd .LC0(%rip), %xmm8
    mulsd %xmm8, %xmm7              # -c3*(dt/dx)
    
    # Save coefficients on stack
    movsd %xmm2, -8(%rbp)           # c1
    movsd %xmm3, -16(%rbp)          # c2
    movsd %xmm7, -24(%rbp)          # -c3*dt/dx
    movsd %xmm5, -32(%rbp)          # smalldens
    movsd %xmm6, -40(%rbp)          # smalle
    
    xor %r11, %r11                  # i = 0
    
.loop_cells:
    cmp %r11, %rdi
    jge .done
    
    mov %r11, %r8
    imul $48, %r8                   # 6 * 8 bytes per cell
    mov %r11, %r9
    imul $40, %r9                   # 5 * 8 bytes per flux face
    
    # Load s0[i] (6 values)
    movsd (%rsi, %r8), %xmm0        # rho0
    movsd 8(%rsi, %r8), %xmm1       # vx0
    movsd 16(%rsi, %r8), %xmm2      # vy0
    movsd 24(%rsi, %r8), %xmm3      # vz0
    movsd 32(%rsi, %r8), %xmm4      # E0
    
    # Load s[i] (5 values, skip internal energy which we don't read)
    movsd (%rdx, %r8), %xmm8        # rho
    movsd 8(%rdx, %r8), %xmm9       # vx
    movsd 16(%rdx, %r8), %xmm10     # vy
    movsd 24(%rdx, %r8), %xmm11     # vz
    movsd 32(%rdx, %r8), %xmm12     # E
    
    # Save to stack
    movsd %xmm0, -48(%rbp)          # rho0
    movsd %xmm1, -56(%rbp)          # vx0
    movsd %xmm2, -64(%rbp)          # vy0
    movsd %xmm3, -72(%rbp)          # vz0
    movsd %xmm4, -80(%rbp)          # E0
    movsd %xmm8, -88(%rbp)          # rho
    movsd %xmm9, -96(%rbp)          # vx
    movsd %xmm10, -104(%rbp)        # vy
    movsd %xmm11, -112(%rbp)        # vz
    movsd %xmm12, -120(%rbp)        # E
    
    # Load flux[i] and flux[i+1]
    movsd (%rcx, %r9), %xmm0        # flux[i][0]
    movsd 8(%rcx, %r9), %xmm1       # flux[i][1]
    movsd 16(%rcx, %r9), %xmm2      # flux[i][2]
    movsd 24(%rcx, %r9), %xmm3      # flux[i][3]
    movsd 32(%rcx, %r9), %xmm4      # flux[i][4]
    
    movsd (%rcx, %r9, 1), %xmm0     # flux[i][0]
    movsd 8(%rcx, %r9, 1), %xmm1    # flux[i][1]
    movsd 16(%rcx, %r9, 1), %xmm2   # flux[i][2]
    movsd 24(%rcx, %r9, 1), %xmm3   # flux[i][3]
    movsd 32(%rcx, %r9, 1), %xmm4   # flux[i][4]
    
    movsd %xmm0, -128(%rbp)         # flux[i][0]
    movsd %xmm1, -136(%rbp)         # flux[i][1]
    movsd %xmm2, -144(%rbp)         # flux[i][2]
    movsd %xmm3, -152(%rbp)         # flux[i][3]
    movsd %xmm4, -160(%rbp)         # flux[i][4]
    
    mov %r9, %r10
    add $40, %r10                   # flux[i+1] offset
    
    movsd (%rcx, %r10), %xmm0       # flux[i+1][0]
    movsd 8(%rcx, %r10), %xmm1      # flux[i+1][1]
    movsd 16(%rcx, %r10), %xmm2     # flux[i+1][2]
    movsd 24(%rcx, %r10), %xmm3     # flux[i+1][3]
    movsd 32(%rcx, %r10), %xmm4     # flux[i+1][4]
    
    movsd %xmm0, -168(%rbp)         # flux[i+1][0]
    movsd %xmm1, -176(%rbp)         # flux[i+1][1]
    movsd %xmm2, -184(%rbp)         # flux[i+1][2]
    movsd %xmm3, -192(%rbp)         # flux[i+1][3]
    movsd %xmm4, -200(%rbp)         # flux[i+1][4]
    
    # Compute W[k] for k=0..4
    # W[0] = c1*U0[0] + c2*Us[0] + factor*(flux[i+1][0] - flux[i][0])
    #      = c1*rho0 + c2*rho + factor*(flux[i+1][0] - flux[i][0])
    
    movsd -8(%rbp), %xmm5           # c1
    movsd -16(%rbp), %xmm6          # c2
    movsd -24(%rbp), %xmm7          # -c3*dt/dx
    
    # W[0]
    movsd -48(%rbp), %xmm0          # rho0
    mulsd %xmm5, %xmm0              # c1*rho0
    movsd -88(%rbp), %xmm1          # rho
    mulsd %xmm6, %xmm1              # c2*rho
    addsd %xmm1, %xmm0              # c1*rho0 + c2*rho
    movsd -168(%rbp), %xmm1         # flux[i+1][0]
    subsd -128(%rbp), %xmm1         # flux[i+1][0] - flux[i][0]
    mulsd %xmm7, %xmm1              # factor * diff
    addsd %xmm1, %xmm0              # W[0]
    movsd %xmm0, -208(%rbp)
    
    # W[1] = c1*rho0*vx0 + c2*rho*vx + factor*(flux[i+1][1] - flux[i][1])
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0          # rho0*vx0
    mulsd %xmm5, %xmm0              # c1*rho0*vx0
    movsd -88(%rbp), %xmm1
    mulsd -96(%rbp), %xmm1          # rho*vx
    mulsd %xmm6, %xmm1              # c2*rho*vx
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    subsd -136(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    # W[2] = c1*rho0*vy0 + c2*rho*vy + factor*(flux[i+1][2] - flux[i][2])
    movsd -48(%rbp), %xmm0
    mulsd -64(%rbp), %xmm0          # rho0*vy0
    mulsd %xmm5, %xmm0              # c1*rho0*vy0
    movsd -88(%rbp), %xmm1
    mulsd -104(%rbp), %xmm1         # rho*vy
    mulsd %xmm6, %xmm1              # c2*rho*vy
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    # W[3] = c1*rho0*vz0 + c2*rho*vz + factor*(flux[i+1][3] - flux[i][3])
    movsd -48(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0          # rho0*vz0
    mulsd %xmm5, %xmm0              # c1*rho0*vz0
    movsd -88(%rbp), %xmm1
    mulsd -112(%rbp), %xmm1         # rho*vz
    mulsd %xmm6, %xmm1              # c2*rho*vz
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)
    
    # W[4] = c1*rho0*E0 + c2*rho*E + factor*(flux[i+1][4] - flux[i][4])
    movsd -48(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0          # rho0*E0
    mulsd %xmm5, %xmm0              # c1*rho0*E0
    movsd -88(%rbp), %xmm1
    mulsd -120(%rbp), %xmm1         # rho*E
    mulsd %xmm6, %xmm1              # c2*rho*E
    addsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1
    subsd -160(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)
    
    # rho' = max(W[0], smalldens)
    movsd -208(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)         # rho'
    
    # vx' = W[1]/rho'
    movsd -216(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -256(%rbp)         # vx'
    
    # vy' = W[2]/rho'
    movsd -224(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp)         # vy'
    
    # vz' = W[3]/rho'
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -272(%rbp)         # vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd -240(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd -40(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -280(%rbp)         # E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd -256(%rbp), %xmm3
    mulsd %xmm3, %xmm3              # vx'^2
    movsd -264(%rbp), %xmm4
    mulsd %xmm4, %xmm4              # vy'^2
    addsd %xmm4, %xmm3
    movsd -272(%rbp), %xmm4
    mulsd %xmm4, %xmm4              # vz'^2
    addsd %xmm4, %xmm3              # vx'^2 + vy'^2 + vz'^2
    
    movsd .LC1(%rip), %xmm4         # 0.5
    mulsd %xmm4, %xmm3              # 0.5*(vx'^2 + vy'^2 + vz'^2)
    
    movsd -280(%rbp), %xmm4         # E'
    subsd %xmm3, %xmm4              # E' - 0.5*...
    movsd -40(%rbp), %xmm2
    maxsd %xmm2, %xmm4
    movsd %xmm4, -288(%rbp)         # e'
    
    # Store results in s[i]
    mov %r11, %r8
    imul $48, %r8
    
    movsd -248(%rbp), %xmm0
    movsd %xmm0, (%rdx, %r8)        # rho'
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 8(%rdx, %r8)       # vx'
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 16(%rdx, %r8)      # vy'
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 24(%rdx, %r8)      # vz'
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 32(%rdx, %r8)      # E'
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 40(%rdx, %r8)      # e'
    
    inc %r11
    jmp .loop_cells
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $256, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double -1.0
.LC1:
    .double 0.5
