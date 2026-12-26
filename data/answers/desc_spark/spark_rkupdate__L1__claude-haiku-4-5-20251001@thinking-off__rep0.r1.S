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
    # Stack: c3 (48), smalldens (56), smalle (64)
    
    mov 48(%rbp), %r8
    movsd (%r8), %xmm4              # c3
    mov 56(%rbp), %r9
    movsd (%r9), %xmm5              # smalldens
    mov 64(%rbp), %r10
    movsd (%r10), %xmm6             # smalle
    
    # Precompute -c3*(dt/dx)
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7              # dt/dx
    mulsd %xmm4, %xmm7              # c3*(dt/dx)
    # negate by multiplying by -1.0
    movsd .neg_one(%rip), %xmm8
    mulsd %xmm8, %xmm7              # -c3*(dt/dx)
    
    xor %r11, %r11                  # i = 0
    
.loop_cells:
    cmp %r11, %rdi
    jge .done
    
    mov %r11, %rax
    imul $48, %rax                  # 6 * 8 bytes per cell
    
    # Load s0[i]
    movsd (%rsi, %rax), %xmm8       # rho0
    movsd 8(%rsi, %rax), %xmm9      # vx0
    movsd 16(%rsi, %rax), %xmm10    # vy0
    movsd 24(%rsi, %rax), %xmm11    # vz0
    movsd 32(%rsi, %rax), %xmm12    # E0
    
    # Load s[i]
    movsd (%rdx, %rax), %xmm13      # rho
    movsd 8(%rdx, %rax), %xmm14     # vx
    movsd 16(%rdx, %rax), %xmm15    # vy
    
    # Save to stack for later use
    movsd %xmm8, -8(%rbp)           # rho0
    movsd %xmm9, -16(%rbp)          # vx0
    movsd %xmm10, -24(%rbp)         # vy0
    movsd %xmm11, -32(%rbp)         # vz0
    movsd %xmm12, -40(%rbp)         # E0
    movsd %xmm13, -48(%rbp)         # rho
    movsd %xmm14, -56(%rbp)         # vx
    movsd %xmm15, -64(%rbp)         # vy
    
    movsd 24(%rdx, %rax), %xmm0
    movsd %xmm0, -72(%rbp)          # vz
    movsd 32(%rdx, %rax), %xmm0
    movsd %xmm0, -80(%rbp)          # E
    
    # Load flux[i] and flux[i+1]
    mov %r11, %rax
    imul $40, %rax
    
    # flux[i]
    movsd (%rcx, %rax), %xmm0
    movsd %xmm0, -88(%rbp)          # flux[i][0]
    movsd 8(%rcx, %rax), %xmm0
    movsd %xmm0, -96(%rbp)          # flux[i][1]
    movsd 16(%rcx, %rax), %xmm0
    movsd %xmm0, -104(%rbp)         # flux[i][2]
    movsd 24(%rcx, %rax), %xmm0
    movsd %xmm0, -112(%rbp)         # flux[i][3]
    movsd 32(%rcx, %rax), %xmm0
    movsd %xmm0, -120(%rbp)         # flux[i][4]
    
    # flux[i+1]
    add $40, %rax
    movsd (%rcx, %rax), %xmm0
    movsd %xmm0, -128(%rbp)         # flux[i+1][0]
    movsd 8(%rcx, %rax), %xmm0
    movsd %xmm0, -136(%rbp)         # flux[i+1][1]
    movsd 16(%rcx, %rax), %xmm0
    movsd %xmm0, -144(%rbp)         # flux[i+1][2]
    movsd 24(%rcx, %rax), %xmm0
    movsd %xmm0, -152(%rbp)         # flux[i+1][3]
    movsd 32(%rcx, %rax), %xmm0
    movsd %xmm0, -160(%rbp)         # flux[i+1][4]
    
    # Compute U0
    movsd -8(%rbp), %xmm8           # rho0
    movsd %xmm8, -168(%rbp)         # U0[0] = rho0
    
    movapd %xmm8, %xmm0
    mulsd -16(%rbp), %xmm0          # rho0*vx0
    movsd %xmm0, -176(%rbp)         # U0[1]
    
    movapd %xmm8, %xmm0
    mulsd -24(%rbp), %xmm0          # rho0*vy0
    movsd %xmm0, -184(%rbp)         # U0[2]
    
    movapd %xmm8, %xmm0
    mulsd -32(%rbp), %xmm0          # rho0*vz0
    movsd %xmm0, -192(%rbp)         # U0[3]
    
    movapd %xmm8, %xmm0
    mulsd -40(%rbp), %xmm0          # rho0*E0
    movsd %xmm0, -200(%rbp)         # U0[4]
    
    # Compute Us
    movsd -48(%rbp), %xmm8          # rho
    movsd %xmm8, -208(%rbp)         # Us[0] = rho
    
    movapd %xmm8, %xmm0
    mulsd -56(%rbp), %xmm0          # rho*vx
    movsd %xmm0, -216(%rbp)         # Us[1]
    
    movapd %xmm8, %xmm0
    mulsd -64(%rbp), %xmm0          # rho*vy
    movsd %xmm0, -224(%rbp)         # Us[2]
    
    movapd %xmm8, %xmm0
    mulsd -72(%rbp), %xmm0          # rho*vz
    movsd %xmm0, -232(%rbp)         # Us[3]
    
    movapd %xmm8, %xmm0
    mulsd -80(%rbp), %xmm0          # rho*E
    movsd %xmm0, -240(%rbp)         # Us[4]
    
    # Compute W[0] = c1*U0[0] + c2*Us[0] + (-c3*dt/dx)*(flux[i+1][0] - flux[i][0])
    movapd %xmm2, %xmm0             # c1
    mulsd -168(%rbp), %xmm0         # c1*U0[0]
    movapd %xmm3, %xmm1             # c2
    mulsd -208(%rbp), %xmm1         # c2*Us[0]
    addsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm1
    subsd -88(%rbp), %xmm1          # flux[i+1][0] - flux[i][0]
    mulsd %xmm7, %xmm1              # (-c3*dt/dx)*(flux[i+1][0] - flux[i][0])
    addsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)         # W[0]
    
    # Compute W[1]
    movapd %xmm2, %xmm0
    mulsd -176(%rbp), %xmm0
    movapd %xmm3, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -136(%rbp), %xmm1
    subsd -96(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)         # W[1]
    
    # Compute W[2]
    movapd %xmm2, %xmm0
    mulsd -184(%rbp), %xmm0
    movapd %xmm3, %xmm1
    mulsd -224(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1
    subsd -104(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)         # W[2]
    
    # Compute W[3]
    movapd %xmm2, %xmm0
    mulsd -192(%rbp), %xmm0
    movapd %xmm3, %xmm1
    mulsd -232(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -112(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)         # W[3]
    
    # Compute W[4]
    movapd %xmm2, %xmm0
    mulsd -200(%rbp), %xmm0
    movapd %xmm3, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -160(%rbp), %xmm1
    subsd -120(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)         # W[4]
    
    # rho' = max(W[0], smalldens)
    movsd -248(%rbp), %xmm0
    maxsd %xmm5, %xmm0
    movsd %xmm0, -288(%rbp)         # rho'
    
    # vx' = W[1]/rho'
    movsd -256(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)         # vx'
    
    # vy' = W[2]/rho'
    movsd -264(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)         # vy'
    
    # vz' = W[3]/rho'
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)         # vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    maxsd %xmm6, %xmm1
    movsd %xmm1, -320(%rbp)         # E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd -296(%rbp), %xmm1
    mulsd %xmm1, %xmm1              # vx'^2
    movsd -304(%rbp), %xmm0
    mulsd %xmm0, %xmm0              # vy'^2
    addsd %xmm0, %xmm1
    movsd -312(%rbp), %xmm0
    mulsd %xmm0, %xmm0              # vz'^2
    addsd %xmm0, %xmm1
    
    movsd .half(%rip), %xmm0
    mulsd %xmm0, %xmm1              # 0.5*(vx'^2 + vy'^2 + vz'^2)
    
    movsd -320(%rbp), %xmm0
    subsd %xmm1, %xmm0              # E' - 0.5*...
    maxsd %xmm6, %xmm0
    movsd %xmm0, -328(%rbp)         # e'
    
    # Store results in s[i]
    mov %r11, %rax
    imul $48, %rax
    
    movsd -288(%rbp), %xmm0
    movsd %xmm0, (%rdx, %rax)       # rho'
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 8(%rdx, %rax)      # vx'
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 16(%rdx, %rax)     # vy'
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 24(%rdx, %rax)     # vz'
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 32(%rdx, %rax)     # E'
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 40(%rdx, %rax)     # e'
    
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
.half:
    .double 0.5
.neg_one:
    .double -1.0
