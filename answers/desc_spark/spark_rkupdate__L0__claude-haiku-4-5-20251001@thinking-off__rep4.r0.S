.globl spark_rkupdate
.text
.align 16

spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2
    # [rsp+8] = c3, [rsp+16] = smalldens, [rsp+24] = smalle
    
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # s0
    mov %rdx, %r14           # s
    mov %rcx, %r15           # flux
    
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    
    # Get stack arguments
    mov 24(%rbp), %rax
    movsd (%rax), %xmm0      # c3
    movsd %xmm0, -40(%rbp)
    
    mov 32(%rbp), %rax
    movsd (%rax), %xmm0      # smalldens
    movsd %xmm0, -48(%rbp)
    
    mov 40(%rbp), %rax
    movsd (%rax), %xmm0      # smalle
    movsd %xmm0, -56(%rbp)
    
    # Compute r = dt / dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # r
    
    xor %rbx, %rbx           # i = 0
    
.loop:
    cmp %rbx, %r12
    jle .done
    
    mov %rbx, %rax
    imul $6, %rax
    mov %rbx, %rcx
    imul $5, %rcx
    
    lea (%r13, %rax), %r8    # a = s0 + 6*i
    lea (%r14, %rax), %r9    # b = s + 6*i
    lea (%r15, %rcx), %r10   # fl = flux + 5*i
    lea 40(%r10), %r11       # fr = fl + 40
    
    # Load a[DENS]
    movsd (%r8), %xmm4
    
    # Compute u0[v] and store
    movsd %xmm4, %xmm0
    movsd %xmm0, -72(%rbp)   # u0[0] = a[DENS]
    
    movsd 8(%r8), %xmm0      # a[VELX]
    mulsd %xmm4, %xmm0
    movsd %xmm0, -80(%rbp)   # u0[1]
    
    movsd 16(%r8), %xmm0     # a[VELY]
    mulsd %xmm4, %xmm0
    movsd %xmm0, -88(%rbp)   # u0[2]
    
    movsd 24(%r8), %xmm0     # a[VELZ]
    mulsd %xmm4, %xmm0
    movsd %xmm0, -96(%rbp)   # u0[3]
    
    movsd 32(%r8), %xmm0     # a[ENER]
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%rsp)      # u0[4]
    
    # Load b[DENS]
    movsd (%r9), %xmm5
    
    # Compute us[v] and store in local stack space
    movsd %xmm5, %xmm0
    movsd %xmm0, 8(%rsp)     # us[0] = b[DENS]
    
    movsd 8(%r9), %xmm0      # b[VELX]
    mulsd %xmm5, %xmm0
    movsd %xmm0, 16(%rsp)    # us[1]
    
    movsd 16(%r9), %xmm0     # b[VELY]
    mulsd %xmm5, %xmm0
    movsd %xmm0, 24(%rsp)    # us[2]
    
    movsd 24(%r9), %xmm0     # b[VELZ]
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rsp)    # us[3]
    
    movsd 32(%r9), %xmm0     # b[ENER]
    mulsd %xmm5, %xmm0
    movsd %xmm0, 40(%rsp)    # us[4]
    
    # Compute u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v])
    movsd -24(%rbp), %xmm6   # c1
    movsd -32(%rbp), %xmm7   # c2
    movsd -40(%rbp), %xmm8   # c3
    movsd -64(%rbp), %xmm9   # r
    
    # v=0
    movsd -72(%rbp), %xmm0   # u0[0]
    mulsd %xmm6, %xmm0
    movsd 8(%rsp), %xmm1     # us[0]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd (%r10), %xmm0      # fl[0]
    movsd (%r11), %xmm2      # fr[0]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2       # r*(fr[0]-fl[0])
    mulsd %xmm8, %xmm2       # c3*r*(fr[0]-fl[0])
    subsd %xmm2, %xmm1
    movsd %xmm1, 48(%rsp)    # u[0]
    
    # v=1
    movsd -80(%rbp), %xmm0   # u0[1]
    mulsd %xmm6, %xmm0
    movsd 16(%rsp), %xmm1    # us[1]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd 8(%r10), %xmm0     # fl[1]
    movsd 8(%r11), %xmm2     # fr[1]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 56(%rsp)    # u[1]
    
    # v=2
    movsd -88(%rbp), %xmm0   # u0[2]
    mulsd %xmm6, %xmm0
    movsd 24(%rsp), %xmm1    # us[2]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd 16(%r10), %xmm0    # fl[2]
    movsd 16(%r11), %xmm2    # fr[2]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 64(%rsp)    # u[2]
    
    # v=3
    movsd -96(%rbp), %xmm0   # u0[3]
    mulsd %xmm6, %xmm0
    movsd 32(%rsp), %xmm1    # us[3]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd 24(%r10), %xmm0    # fl[3]
    movsd 24(%r11), %xmm2    # fr[3]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 72(%rsp)    # u[3]
    
    # v=4
    movsd (%rsp), %xmm0      # u0[4]
    mulsd %xmm6, %xmm0
    movsd 40(%rsp), %xmm1    # us[4]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd 32(%r10), %xmm0    # fl[4]
    movsd 32(%r11), %xmm2    # fr[4]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 80(%rsp)    # u[4]
    
    # rho = max(u[0], smalldens)
    movsd 48(%rsp), %xmm0    # u[0]
    movsd -48(%rbp), %xmm1   # smalldens
    comisd %xmm1, %xmm0
    jge .use_u0
    movsd %xmm1, %xmm0
.use_u0:
    movsd %xmm0, -72(%rbp)   # rho
    
    # vx = u[1] / rho
    movsd 56(%rsp), %xmm0    # u[1]
    divsd -72(%rbp), %xmm0
    movsd %xmm0, -80(%rbp)   # vx
    
    # vy = u[2] / rho
    movsd 64(%rsp), %xmm0    # u[2]
    divsd -72(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)   # vy
    
    # vz = u[3] / rho
    movsd 72(%rsp), %xmm0    # u[3]
    divsd -72(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)   # vz
    
    # e = u[4] / rho
    movsd 80(%rsp), %xmm0    # u[4]
    divsd -72(%rbp), %xmm0
    movsd %xmm0, (%rsp)      # e
    
    # e = max(e, smalle)
    movsd (%rsp), %xmm0
    movsd -56(%rbp), %xmm1   # smalle
    comisd %xmm1, %xmm0
    jge .use_e
    movsd %xmm1, %xmm0
.use_e:
    movsd %xmm0, (%rsp)      # e
    
    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd -80(%rbp), %xmm0   # vx
    mulsd %xmm0, %xmm0       # vx^2
    movsd -88(%rbp), %xmm1   # vy
    mulsd %xmm1, %xmm1       # vy^2
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1   # vz
    mulsd %xmm1, %xmm1       # vz^2
    addsd %xmm1, %xmm0       # vx^2+vy^2+vz^2
    
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0       # 0.5*(vx^2+vy^2+vz^2)
    movsd (%rsp), %xmm1      # e
    subsd %xmm0, %xmm1       # ei
    movsd %xmm1, 8(%rsp)     # ei
    
    # ei = max(ei, smalle)
    movsd 8(%rsp), %xmm0
    movsd -56(%rbp), %xmm1   # smalle
    comisd %xmm1, %xmm0
    jge .use_ei
    movsd %xmm1, %xmm0
.use_ei:
    movsd %xmm0, 8(%rsp)     # ei
    
    # Store results
    movsd -72(%rbp), %xmm0
    movsd %xmm0, (%r9)       # b[DENS]
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, 8(%r9)      # b[VELX]
    
    movsd -88(%rbp), %xmm0
    movsd %xmm0, 16(%r9)     # b[VELY]
    
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 24(%r9)     # b[VELZ]
    
    movsd (%rsp), %xmm0
    movsd %xmm0, 32(%r9)     # b[ENER]
    
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 40(%r9)     # b[EINT]
    
    inc %rbx
    jmp .loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .data
.half: .double 0.5
