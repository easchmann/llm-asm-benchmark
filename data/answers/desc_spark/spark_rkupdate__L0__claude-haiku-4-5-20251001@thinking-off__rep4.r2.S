.globl spark_rkupdate
.text
.align 16

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    
    # Allocate space: we need room for:
    # - 5 doubles for u0
    # - 5 doubles for us
    # - 5 doubles for u
    # - 1 double for rho
    # - 1 double for vx, vy, vz, e, ei (can reuse)
    # Plus saved registers
    sub $200, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments in registers (System V AMD64 ABI):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # Stack args (after return address and alignment):
    # 16(%rbp) = c3
    # 24(%rbp) = smalldens
    # 32(%rbp) = smalle
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # s0
    mov %rdx, %r14           # s
    mov %rcx, %r15           # flux
    
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -40(%rbp)   # c3
    
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -48(%rbp)   # smalldens
    
    movsd 32(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)   # smalle
    
    # Compute r = dt / dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # r
    
    xor %rbx, %rbx           # i = 0
    
.loop:
    cmp %r12, %rbx
    jge .done
    
    # Calculate offsets
    mov %rbx, %rax
    imul $6, %rax            # 6*i for s0/s indexing
    mov %rbx, %rcx
    imul $5, %rcx            # 5*i for flux indexing
    
    # Address calculations
    lea (%r13, %rax,8), %r8  # a = s0 + 6*i (in doubles, so multiply by 8)
    lea (%r14, %rax,8), %r9  # b = s + 6*i
    lea (%r15, %rcx,8), %r10 # fl = flux + 5*i
    lea (%r10, %rcx,8), %r11 # fr = fl + 5*i (add another 5*i*8)
    
    # Wait, that's wrong. Let me recalculate:
    # a = s0 + 6*i means s0[6*i], which as a byte offset is 6*i*8 = 48*i
    # But arrays are already in doubles, so we work in bytes
    
    mov %rbx, %rax
    imul $48, %rax           # 6*i*8 bytes
    mov %rbx, %rcx
    imul $40, %rcx           # 5*i*8 bytes
    
    lea (%r13, %rax), %r8    # a = s0 + 6*i (in bytes)
    lea (%r14, %rax), %r9    # b = s + 6*i
    lea (%r15, %rcx), %r10   # fl = flux + 5*i
    lea 40(%r10), %r11       # fr = fl + 40 (5 elements * 8 bytes)
    
    # Stack layout (from -200(%rbp)):
    # -200 to -160: u0[5]
    # -160 to -120: us[5]
    # -120 to -80: u[5]
    # -80: rho
    # -72: vx
    # -64: vy
    # -56: vz
    # -48: e
    # -40: ei
    
    # Load a[DENS], a[VELX], etc.
    movsd (%r8), %xmm4       # a[DENS]
    movsd 8(%r8), %xmm0      # a[VELX]
    movsd 16(%r8), %xmm1     # a[VELY]
    movsd 24(%r8), %xmm2     # a[VELZ]
    movsd 32(%r8), %xmm3     # a[ENER]
    
    # Compute u0[v]
    movsd %xmm4, -200(%rbp)  # u0[0] = a[DENS]
    mulsd %xmm4, %xmm0
    movsd %xmm0, -192(%rbp)  # u0[1] = a[DENS]*a[VELX]
    movsd 16(%r8), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -184(%rbp)  # u0[2] = a[DENS]*a[VELY]
    movsd 24(%r8), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -176(%rbp)  # u0[3] = a[DENS]*a[VELZ]
    movsd 32(%r8), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -168(%rbp)  # u0[4] = a[DENS]*a[ENER]
    
    # Load b[DENS]
    movsd (%r9), %xmm5       # b[DENS]
    
    # Compute us[v]
    movsd %xmm5, -160(%rbp)  # us[0] = b[DENS]
    movsd 8(%r9), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -152(%rbp)  # us[1]
    movsd 16(%r9), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -144(%rbp)  # us[2]
    movsd 24(%r9), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -136(%rbp)  # us[3]
    movsd 32(%r9), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -128(%rbp)  # us[4]
    
    # Load coefficients
    movsd -24(%rbp), %xmm6   # c1
    movsd -32(%rbp), %xmm7   # c2
    movsd -40(%rbp), %xmm8   # c3
    movsd -64(%rbp), %xmm9   # r
    
    # Compute u[v] for each v
    # v=0
    movsd -200(%rbp), %xmm0  # u0[0]
    mulsd %xmm6, %xmm0
    movsd -160(%rbp), %xmm1  # us[0]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd (%r10), %xmm0      # fl[0]
    movsd (%r11), %xmm2      # fr[0]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2       # r*(fr[0]-fl[0])
    mulsd %xmm8, %xmm2       # c3*r*(fr[0]-fl[0])
    subsd %xmm2, %xmm1
    movsd %xmm1, -120(%rbp)  # u[0]
    
    # v=1
    movsd -192(%rbp), %xmm0  # u0[1]
    mulsd %xmm6, %xmm0
    movsd -152(%rbp), %xmm1  # us[1]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd 8(%r10), %xmm0     # fl[1]
    movsd 8(%r11), %xmm2     # fr[1]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)  # u[1]
    
    # v=2
    movsd -184(%rbp), %xmm0  # u0[2]
    mulsd %xmm6, %xmm0
    movsd -144(%rbp), %xmm1  # us[2]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd 16(%r10), %xmm0    # fl[2]
    movsd 16(%r11), %xmm2    # fr[2]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp)  # u[2]
    
    # v=3
    movsd -176(%rbp), %xmm0  # u0[3]
    mulsd %xmm6, %xmm0
    movsd -136(%rbp), %xmm1  # us[3]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd 24(%r10), %xmm0    # fl[3]
    movsd 24(%r11), %xmm2    # fr[3]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)   # u[3]
    
    # v=4
    movsd -168(%rbp), %xmm0  # u0[4]
    mulsd %xmm6, %xmm0
    movsd -128(%rbp), %xmm1  # us[4]
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd 32(%r10), %xmm0    # fl[4]
    movsd 32(%r11), %xmm2    # fr[4]
    subsd %xmm0, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp)   # u[4]
    
    # rho = max(u[0], smalldens)
    movsd -120(%rbp), %xmm0  # u[0]
    movsd -48(%rbp), %xmm1   # smalldens
    comisd %xmm1, %xmm0
    jae .skip_rho_clamp
    movsd %xmm1, %xmm0
.skip_rho_clamp:
    movsd %xmm0, -80(%rbp)   # rho
    
    # vx = u[1] / rho
    movsd -112(%rbp), %xmm0  # u[1]
    movsd -80(%rbp), %xmm1   # rho
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)   # vx
    
    # vy = u[2] / rho
    movsd -104(%rbp), %xmm0  # u[2]
    movsd -80(%rbp), %xmm1   # rho
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # vy
    
    # vz = u[3] / rho
    movsd -96(%rbp), %xmm0   # u[3]
    movsd -80(%rbp), %xmm1   # rho
    divsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)   # vz
    
    # e = u[4] / rho
    movsd -88(%rbp), %xmm0   # u[4]
    movsd -80(%rbp), %xmm1   # rho
    divsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)   # e
    
    # e = max(e, smalle)
    movsd -56(%rbp), %xmm0   # smalle (was at -56)
    # Actually we stored smalle at -56(%rbp) earlier, now we have vz there
    # Need to reload smalle
    movsd 32(%rbp), %xmm1    # smalle from stack arg
    movsd -48(%rbp), %xmm0   # e
    comisd %xmm1, %xmm0
    jae .skip_e_clamp
    movsd %xmm1, %xmm0
.skip_e_clamp:
    movsd %xmm0, -48(%rbp)   # e
    
    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd -72(%rbp), %xmm0   # vx
    mulsd %xmm0, %xmm0       # vx^2
    movsd -64(%rbp), %xmm1   # vy
    mulsd %xmm1, %xmm1       # vy^2
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1   # vz
    mulsd %xmm1, %xmm1       # vz^2
    addsd %xmm1, %xmm0       # vx^2+vy^2+vz^2
    
    movsd .LC0(%rip), %xmm1  # 0.5
    mulsd %xmm1, %xmm0       # 0.5*(vx^2+vy^2+vz^2)
    movsd -48(%rbp), %xmm1   # e
    subsd %xmm0, %xmm1       # ei
    movsd %xmm1, -40(%rbp)   # ei
    
    # ei = max(ei, smalle)
    movsd 32(%rbp), %xmm1    # smalle
    movsd -40(%rbp), %xmm0   # ei
    comisd %xmm1, %xmm0
    jae .skip_ei_clamp
    movsd %xmm1, %xmm0
.skip_ei_clamp:
    movsd %xmm0, -40(%rbp)   # ei
    
    # Store results in b
    movsd -80(%rbp), %xmm0
    movsd %xmm0, (%r9)       # b[DENS]
    
    movsd -72(%rbp), %xmm0
    movsd %xmm0, 8(%r9)      # b[VELX]
    
    movsd -64(%rbp), %xmm0
    movsd %xmm0, 16(%r9)     # b[VELY]
    
    movsd -56(%rbp), %xmm0
    movsd %xmm0, 24(%r9)     # b[VELZ]
    
    movsd -48(%rbp), %xmm0
    movsd %xmm0, 32(%r9)     # b[ENER]
    
    movsd -40(%rbp), %xmm0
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

.section .rodata
.align 8
.LC0: .double 0.5
