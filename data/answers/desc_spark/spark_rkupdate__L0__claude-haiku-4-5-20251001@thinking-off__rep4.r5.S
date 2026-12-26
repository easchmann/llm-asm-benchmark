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
    
    # Allocate space for locals
    # u0[5] = 40 bytes
    # us[5] = 40 bytes
    # u[5] = 40 bytes
    # rho, vx, vy, vz, e, ei = 48 bytes
    # Total: 168 bytes, round to 176 for 16-byte alignment
    sub $176, %rsp
    
    # Arguments (System V calling convention):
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
    
    # Save floating point parameters
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    movsd %xmm4, -40(%rbp)   # c3
    movsd %xmm5, -48(%rbp)   # smalldens
    movsd %xmm6, -56(%rbp)   # smalle
    
    # Local variable offsets from %rsp:
    # 0-39: u0[5]
    # 40-79: us[5]
    # 80-119: u[5]
    # 120: rho
    # 128: vx
    # 136: vy
    # 144: vz
    # 152: e
    # 160: ei
    
    # Compute r = dt / dx
    movsd -8(%rbp), %xmm0    # dt
    movsd -16(%rbp), %xmm1   # dx
    divsd %xmm1, %xmm0       # dt/dx = r
    movsd %xmm0, -64(%rbp)   # save r
    
    xor %rbx, %rbx           # i = 0
    
.loop:
    cmp %r12, %rbx
    jge .done
    
    # Calculate byte offsets
    mov %rbx, %rax
    imul $48, %rax           # 6*i*8 bytes (6 doubles per cell)
    mov %rbx, %rcx
    imul $40, %rcx           # 5*i*8 bytes (5 flux components per face)
    
    # Address calculations
    lea (%r13, %rax), %r8    # a = s0 + 6*i
    lea (%r14, %rax), %r9    # b = s + 6*i
    lea (%r15, %rcx), %r10   # fl = flux + 5*i
    lea 40(%r10), %r11       # fr = fl + 40 (5 elements * 8 bytes)
    
    # Load a[0..4]
    movsd (%r8), %xmm5       # a[DENS]
    movsd 8(%r8), %xmm6      # a[VELX]
    movsd 16(%r8), %xmm7     # a[VELY]
    movsd 24(%r8), %xmm8     # a[VELZ]
    movsd 32(%r8), %xmm9     # a[ENER]
    
    # Compute u0[0..4]
    movsd %xmm5, (%rsp)      # u0[0] = a[DENS]
    
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 8(%rsp)     # u0[1] = a[DENS]*a[VELX]
    
    movsd %xmm7, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 16(%rsp)    # u0[2] = a[DENS]*a[VELY]
    
    movsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 24(%rsp)    # u0[3] = a[DENS]*a[VELZ]
    
    movsd %xmm9, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rsp)    # u0[4] = a[DENS]*a[ENER]
    
    # Load b[0..4]
    movsd (%r9), %xmm5       # b[DENS]
    movsd 8(%r9), %xmm6      # b[VELX]
    movsd 16(%r9), %xmm7     # b[VELY]
    movsd 24(%r9), %xmm8     # b[VELZ]
    movsd 32(%r9), %xmm9     # b[ENER]
    
    # Compute us[0..4]
    movsd %xmm5, 40(%rsp)    # us[0] = b[DENS]
    
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 48(%rsp)    # us[1] = b[DENS]*b[VELX]
    
    movsd %xmm7, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 56(%rsp)    # us[2] = b[DENS]*b[VELY]
    
    movsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 64(%rsp)    # us[3] = b[DENS]*b[VELZ]
    
    movsd %xmm9, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 72(%rsp)    # us[4] = b[DENS]*b[ENER]
    
    # Load parameters
    movsd -24(%rbp), %xmm2   # c1
    movsd -32(%rbp), %xmm3   # c2
    movsd -40(%rbp), %xmm4   # c3
    movsd -48(%rbp), %xmm11  # smalldens
    movsd -56(%rbp), %xmm12  # smalle
    movsd -64(%rbp), %xmm10  # r
    
    # Compute u[v] for v=0..4
    # u[v] = c1*u0[v] + c2*us[v] + c3*-(r*(fr[v]-fl[v]))
    
    # v=0
    movsd (%r10), %xmm0      # fl[0]
    movsd (%r11), %xmm1      # fr[0]
    subsd %xmm0, %xmm1       # fr[0] - fl[0]
    mulsd %xmm10, %xmm1      # r*(fr[0]-fl[0])
    mulsd %xmm4, %xmm1       # c3*r*(fr[0]-fl[0])
    
    movsd (%rsp), %xmm0      # u0[0]
    mulsd %xmm2, %xmm0       # c1*u0[0]
    movsd 40(%rsp), %xmm5    # us[0]
    mulsd %xmm3, %xmm5       # c2*us[0]
    addsd %xmm5, %xmm0       # c1*u0[0] + c2*us[0]
    subsd %xmm1, %xmm0       # - c3*r*(fr[0]-fl[0])
    movsd %xmm0, 80(%rsp)    # u[0]
    
    # v=1
    movsd 8(%r10), %xmm0     # fl[1]
    movsd 8(%r11), %xmm1     # fr[1]
    subsd %xmm0, %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 8(%rsp), %xmm0     # u0[1]
    mulsd %xmm2, %xmm0
    movsd 48(%rsp), %xmm5    # us[1]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)    # u[1]
    
    # v=2
    movsd 16(%r10), %xmm0    # fl[2]
    movsd 16(%r11), %xmm1    # fr[2]
    subsd %xmm0, %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 16(%rsp), %xmm0    # u0[2]
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm5    # us[2]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)    # u[2]
    
    # v=3
    movsd 24(%r10), %xmm0    # fl[3]
    movsd 24(%r11), %xmm1    # fr[3]
    subsd %xmm0, %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 24(%rsp), %xmm0    # u0[3]
    mulsd %xmm2, %xmm0
    movsd 64(%rsp), %xmm5    # us[3]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)   # u[3]
    
    # v=4
    movsd 32(%r10), %xmm0    # fl[4]
    movsd 32(%r11), %xmm1    # fr[4]
    subsd %xmm0, %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 32(%rsp), %xmm0    # u0[4]
    mulsd %xmm2, %xmm0
    movsd 72(%rsp), %xmm5    # us[4]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)   # u[4]
    
    # rho = max(u[0], smalldens)
    movsd 80(%rsp), %xmm0    # u[0]
    maxsd %xmm11, %xmm0      # max(u[0], smalldens)
    movsd %xmm0, 120(%rsp)   # save rho
    
    # vx = u[1] / rho
    movsd 88(%rsp), %xmm1    # u[1]
    divsd %xmm0, %xmm1
    movsd %xmm1, 128(%rsp)   # save vx
    
    # vy = u[2] / rho
    movsd 96(%rsp), %xmm1    # u[2]
    movsd 120(%rsp), %xmm0   # rho
    divsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)   # save vy
    
    # vz = u[3] / rho
    movsd 104(%rsp), %xmm1   # u[3]
    divsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)   # save vz
    
    # e = u[4] / rho
    movsd 112(%rsp), %xmm1   # u[4]
    divsd %xmm0, %xmm1
    maxsd %xmm12, %xmm1      # max(e, smalle)
    movsd %xmm1, 152(%rsp)   # save e
    
    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd 128(%rsp), %xmm0   # vx
    mulsd %xmm0, %xmm0       # vx^2
    
    movsd 136(%rsp), %xmm1   # vy
    mulsd %xmm1, %xmm1       # vy^2
    addsd %xmm1, %xmm0
    
    movsd 144(%rsp), %xmm1   # vz
    mulsd %xmm1, %xmm1       # vz^2
    addsd %xmm1, %xmm0       # vx^2 + vy^2 + vz^2
    
    movsd .LC0(%rip), %xmm1  # 0.5
    mulsd %xmm1, %xmm0       # 0.5 * (vx^2 + vy^2 + vz^2)
    
    movsd 152(%rsp), %xmm1   # e
    subsd %xmm0, %xmm1       # ei
    maxsd %xmm12, %xmm1      # max(ei, smalle)
    movsd %xmm1, 160(%rsp)   # save ei
    
    # Store results in b
    movsd 120(%rsp), %xmm0
    movsd %xmm0, (%r9)       # b[DENS]
    
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%r9)      # b[VELX]
    
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%r9)     # b[VELY]
    
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%r9)     # b[VELZ]
    
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%r9)     # b[ENER]
    
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 40(%r9)     # b[EINT]
    
    inc %rbx
    jmp .loop
    
.done:
    add $176, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0: .double 0.5
