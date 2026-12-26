.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $264, %rsp
    
    # Store FP parameters on stack
    movsd %xmm2, 0(%rsp)         # c1
    movsd %xmm3, 8(%rsp)         # c2
    movsd %xmm4, 16(%rsp)        # c3
    movsd %xmm5, 24(%rsp)        # smalldens
    movsd %xmm6, 32(%rsp)        # smalle
    movsd %xmm0, 40(%rsp)        # dt
    movsd %xmm1, 48(%rsp)        # dx
    
    # Save integer parameters in registers
    mov %rdi, %r12               # n
    mov %rsi, %r13               # s0
    mov %rdx, %r14               # s
    mov %rcx, %r15               # flux
    
    # Compute c3 * dt / dx
    movsd 40(%rsp), %xmm0        # dt
    movsd 48(%rsp), %xmm1        # dx
    divsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1        # c3
    mulsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)        # c3_dt_dx
    
    xor %r8, %r8                 # i = 0
    
.Lloop:
    cmp %r12, %r8
    jge .Ldone
    
    # Byte offsets
    mov %r8, %r9
    imul $48, %r9                # 6*i*8 for s0/s
    
    mov %r8, %r10
    imul $40, %r10               # 5*i*8 for flux
    
    # Load s0 values
    movsd 0(%r13, %r9), %xmm0    # rho0
    movsd 8(%r13, %r9), %xmm1    # vx0
    movsd 16(%r13, %r9), %xmm2   # vy0
    movsd 24(%r13, %r9), %xmm3   # vz0
    movsd 32(%r13, %r9), %xmm4   # E0
    
    # Conserved from s0
    movapd %xmm0, %xmm5
    mulsd %xmm0, %xmm1           # mx0
    mulsd %xmm0, %xmm2           # my0
    mulsd %xmm0, %xmm3           # mz0
    mulsd %xmm0, %xmm4           # e0
    
    movsd %xmm5, 64(%rsp)        # mass0
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    
    # Load s values
    movsd 0(%r14, %r9), %xmm0    # rho
    movsd 8(%r14, %r9), %xmm1    # vx
    movsd 16(%r14, %r9), %xmm2   # vy
    movsd 24(%r14, %r9), %xmm3   # vz
    movsd 32(%r14, %r9), %xmm4   # E
    
    # Conserved from s
    movapd %xmm0, %xmm5
    mulsd %xmm0, %xmm1           # mx
    mulsd %xmm0, %xmm2           # my
    mulsd %xmm0, %xmm3           # mz
    mulsd %xmm0, %xmm4           # e
    
    movsd %xmm5, 104(%rsp)       # mass
    movsd %xmm1, 112(%rsp)
    movsd %xmm2, 120(%rsp)
    movsd %xmm3, 128(%rsp)
    movsd %xmm4, 136(%rsp)
    
    # Load flux_left
    movsd 0(%r15, %r10), %xmm0
    movsd 8(%r15, %r10), %xmm1
    movsd 16(%r15, %r10), %xmm2
    movsd 24(%r15, %r10), %xmm3
    movsd 32(%r15, %r10), %xmm4
    
    movsd %xmm0, 144(%rsp)
    movsd %xmm1, 152(%rsp)
    movsd %xmm2, 160(%rsp)
    movsd %xmm3, 168(%rsp)
    movsd %xmm4, 176(%rsp)
    
    # Load flux_right
    add $40, %r10
    movsd 0(%r15, %r10), %xmm0
    movsd 8(%r15, %r10), %xmm1
    movsd 16(%r15, %r10), %xmm2
    movsd 24(%r15, %r10), %xmm3
    movsd 32(%r15, %r10), %xmm4
    
    movsd %xmm0, 184(%rsp)
    movsd %xmm1, 192(%rsp)
    movsd %xmm2, 200(%rsp)
    movsd %xmm3, 208(%rsp)
    movsd %xmm4, 216(%rsp)
    
    # Compute flux differences
    movsd 56(%rsp), %xmm0
    
    movsd 184(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 224(%rsp)
    
    movsd 192(%rsp), %xmm1
    subsd 152(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 232(%rsp)
    
    movsd 200(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 240(%rsp)
    
    movsd 208(%rsp), %xmm1
    subsd 168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 216(%rsp), %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 256(%rsp)
    
    # Compute updated conserved values
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    
    movsd 64(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd 224(%rsp), %xmm4
    movsd %xmm4, 64(%rsp)
    
    movsd 72(%rsp), %xmm2
    movsd 112(%rsp), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd 232(%rsp), %xmm4
    movsd %xmm4, 72(%rsp)
    
    movsd 80(%rsp), %xmm2
    movsd 120(%rsp), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd 240(%rsp), %xmm4
    movsd %xmm4, 80(%rsp)
    
    movsd 88(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd 248(%rsp), %xmm4
    movsd %xmm4, 88(%rsp)
    
    movsd 96(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd 256(%rsp), %xmm4
    movsd %xmm4, 96(%rsp)
    
    # Clamp density
    movsd 64(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)
    
    # Compute velocities
    movsd 72(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    
    movsd 80(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)
    
    movsd 88(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 88(%rsp)
    
    # Compute total energy per mass
    movsd 96(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd 32(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 96(%rsp)
    
    # Compute internal energy
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0           # vx^2
    
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1           # vy^2
    addsd %xmm1, %xmm0
    
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1           # vz^2
    addsd %xmm1, %xmm0           # v_squared
    
    movsd .Lhalf(%rip), %xmm1
    mulsd %xmm1, %xmm0           # 0.5 * v_squared
    
    movsd 96(%rsp), %xmm1
    subsd %xmm0, %xmm1           # E - 0.5*v^2
    movsd 32(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 104(%rsp)
    
    # Store results
    mov %r8, %r11
    imul $48, %r11
    
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 0(%r14, %r11)
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 8(%r14, %r11)
    
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 16(%r14, %r11)
    
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 24(%r14, %r11)
    
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 32(%r14, %r11)
    
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 40(%r14, %r11)
    
    inc %r8
    jmp .Lloop
    
.Ldone:
    add $264, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
