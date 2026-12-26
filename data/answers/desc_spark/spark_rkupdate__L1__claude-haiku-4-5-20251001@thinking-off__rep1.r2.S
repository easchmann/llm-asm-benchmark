.section .text
.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $112, %rsp
    
    # Save parameters on stack
    mov %rdi, %r12          # n
    mov %rsi, %r13          # s0
    mov %rdx, %r14          # s
    mov %rcx, %r15          # flux
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Compute dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)  # dt/dx stored
    
    xor %rbx, %rbx          # i = 0
    
.loop_i:
    cmp %rbx, %r12
    jle .end_loop
    
    # Calculate addresses
    mov %rbx, %rax
    imul $48, %rax          # 6 doubles * 8 bytes per cell
    
    # Load U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0)
    movsd (%r13, %rax), %xmm0       # rho0
    movsd 8(%r13, %rax), %xmm1      # vx0
    movsd 16(%r13, %rax), %xmm2     # vy0
    movsd 24(%r13, %rax), %xmm3     # vz0
    movsd 32(%r13, %rax), %xmm4     # E0
    
    # Store U0 components
    movsd %xmm0, 0(%rsp)            # U0[0] = rho0
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)            # U0[1] = rho0*vx0
    movsd (%r13, %rax), %xmm5       # rho0 again
    movsd 16(%r13, %rax), %xmm6     # vy0
    mulsd %xmm5, %xmm6
    movsd %xmm6, 16(%rsp)           # U0[2] = rho0*vy0
    movsd (%r13, %rax), %xmm7       # rho0
    movsd 24(%r13, %rax), %xmm8     # vz0
    mulsd %xmm7, %xmm8
    movsd %xmm8, 24(%rsp)           # U0[3] = rho0*vz0
    movsd (%r13, %rax), %xmm9       # rho0
    movsd 32(%r13, %rax), %xmm10    # E0
    mulsd %xmm9, %xmm10
    movsd %xmm10, 32(%rsp)          # U0[4] = rho0*E0
    
    # Load Us = (rho, rho*vx, rho*vy, rho*vz, rho*E)
    movsd (%r14, %rax), %xmm0       # rho
    movsd 8(%r14, %rax), %xmm1      # vx
    movsd 16(%r14, %rax), %xmm2     # vy
    movsd 24(%r14, %rax), %xmm3     # vz
    movsd 32(%r14, %rax), %xmm4     # E
    
    movsd %xmm0, 40(%rsp)           # Us[0] = rho
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)           # Us[1] = rho*vx
    movsd (%r14, %rax), %xmm5       # rho again
    mulsd %xmm5, %xmm2
    movsd %xmm2, 56(%rsp)           # Us[2] = rho*vy
    movsd (%r14, %rax), %xmm6       # rho
    mulsd %xmm6, %xmm3
    movsd %xmm3, 64(%rsp)           # Us[3] = rho*vz
    movsd (%r14, %rax), %xmm7       # rho
    mulsd %xmm7, %xmm4
    movsd %xmm4, 72(%rsp)           # Us[4] = rho*E
    
    # Process each component k=0..4
    xor %rcx, %rcx                  # k = 0
    
.loop_k:
    cmp $5, %rcx
    jge .end_loop_k
    
    # flux[i][k] and flux[i+1][k]
    mov %rbx, %rdx
    imul $40, %rdx                  # 5*i*8
    add %rcx, %rdx
    imul $8, %rdx
    
    movsd (%r15, %rdx), %xmm0       # flux[i][k]
    add $40, %rdx                   # move to flux[i+1]
    movsd (%r15, %rdx), %xmm1       # flux[i+1][k]
    subsd %xmm0, %xmm1              # flux[i+1][k] - flux[i][k]
    
    # W[k] = c1*U0[k] + c2*Us[k] + c3*(-dt/dx)*(flux[i+1][k] - flux[i][k])
    mov %rcx, %rdx
    imul $8, %rdx
    
    movsd -24(%rbp), %xmm2          # c1
    mulsd (%rsp, %rdx), %xmm2       # c1*U0[k]
    
    movsd -32(%rbp), %xmm3          # c2
    mulsd 40(%rsp, %rdx), %xmm3     # c2*Us[k]
    
    movsd -40(%rbp), %xmm4          # c3
    movsd -64(%rbp), %xmm5          # dt/dx
    mulsd %xmm5, %xmm4              # c3*dt/dx
    mulsd %xmm1, %xmm4              # c3*dt/dx*(flux[i+1][k]-flux[i][k])
    xorpd %xmm7, %xmm7
    subsd %xmm4, %xmm7              # -c3*dt/dx*... (0.0 - c3*...)
    
    addsd %xmm3, %xmm2
    addsd %xmm7, %xmm2
    
    mov %rcx, %rdx
    imul $8, %rdx
    add $80, %rdx                   # W array at offset 80
    movsd %xmm2, (%rsp, %rdx)       # W[k]
    
    inc %rcx
    jmp .loop_k
    
.end_loop_k:
    # rho' = max(W[0], smalldens)
    movsd 80(%rsp), %xmm0           # W[0]
    movsd -48(%rbp), %xmm1          # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)          # save rho'
    
    # vx' = W[1]/rho'
    movsd 88(%rsp), %xmm1           # W[1]
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)          # save vx'
    
    # vy' = W[2]/rho'
    movsd 96(%rsp), %xmm2           # W[2]
    movsd -72(%rbp), %xmm0          # rho'
    divsd %xmm0, %xmm2
    movsd %xmm2, -88(%rbp)          # save vy'
    
    # vz' = W[3]/rho'
    movsd 104(%rsp), %xmm3          # W[3]
    movsd -72(%rbp), %xmm0          # rho'
    divsd %xmm0, %xmm3
    movsd %xmm3, -96(%rbp)          # save vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd 112(%rsp), %xmm4          # W[4]
    movsd -72(%rbp), %xmm0          # rho'
    divsd %xmm0, %xmm4
    movsd -56(%rbp), %xmm5          # smalle
    maxsd %xmm5, %xmm4
    movsd %xmm4, -104(%rbp)         # save E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd -80(%rbp), %xmm1          # vx'
    mulsd %xmm1, %xmm1              # vx'^2
    
    movsd -88(%rbp), %xmm2          # vy'
    mulsd %xmm2, %xmm2              # vy'^2
    addsd %xmm2, %xmm1              # vx'^2 + vy'^2
    
    movsd -96(%rbp), %xmm3          # vz'
    mulsd %xmm3, %xmm3              # vz'^2
    addsd %xmm3, %xmm1              # vx'^2 + vy'^2 + vz'^2
    
    movsd .LC0(%rip), %xmm0         # 0.5
    mulsd %xmm0, %xmm1              # 0.5*(vx'^2 + vy'^2 + vz'^2)
    
    movsd -104(%rbp), %xmm0         # E'
    subsd %xmm1, %xmm0              # E' - 0.5*...
    
    movsd -56(%rbp), %xmm5          # smalle
    maxsd %xmm5, %xmm0
    movsd %xmm0, -112(%rbp)         # save e'
    
    # Store results to s[i]
    mov %rbx, %rax
    imul $48, %rax
    
    movsd -72(%rbp), %xmm0
    movsd %xmm0, (%r14, %rax)       # s[i].density
    
    movsd -80(%rbp), %xmm1
    movsd %xmm1, 8(%r14, %rax)      # s[i].vx
    
    movsd -88(%rbp), %xmm2
    movsd %xmm2, 16(%r14, %rax)     # s[i].vy
    
    movsd -96(%rbp), %xmm3
    movsd %xmm3, 24(%r14, %rax)     # s[i].vz
    
    movsd -104(%rbp), %xmm4
    movsd %xmm4, 32(%r14, %rax)     # s[i].E
    
    movsd -112(%rbp), %xmm5
    movsd %xmm5, 40(%r14, %rax)     # s[i].e
    
    inc %rbx
    jmp .loop_i
    
.end_loop:
    add $112, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.5
