.global spark_rkupdate

.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $80, %rsp
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # s0
    mov %rdx, %r14            # s
    mov %rcx, %r15            # flux
    
    movsd %xmm0, -80(%rbp)    # dt
    movsd %xmm1, -72(%rbp)    # dx
    movsd %xmm2, -64(%rbp)    # c1
    movsd %xmm3, -56(%rbp)    # c2
    movsd %xmm4, -48(%rbp)    # c3
    
    movsd -48(%rbp), %xmm5
    mulsd -80(%rbp), %xmm5
    divsd -72(%rbp), %xmm5
    movsd %xmm5, -40(%rbp)
    
    movsd 16(%rbp), %xmm6
    movsd 24(%rbp), %xmm7
    movsd %xmm6, -32(%rbp)
    movsd %xmm7, -24(%rbp)
    
    xor %r8d, %r8d
    
.cell_loop:
    cmp %r12, %r8
    jge .cell_loop_end
    
    mov %r8, %r9
    imul $6, %r9
    mov %r8, %r10
    imul $5, %r10
    
    # Load s0
    movsd (%r13,%r9,8), %xmm0     # rho0
    movsd 8(%r13,%r9,8), %xmm1    # vx0
    movsd 16(%r13,%r9,8), %xmm2   # vy0
    movsd 24(%r13,%r9,8), %xmm3   # vz0
    movsd 32(%r13,%r9,8), %xmm4   # e0
    
    # Store s0 temporarily
    movsd %xmm0, -16(%rbp)
    movsd %xmm1, -15(%rbp)
    
    # Load s
    movsd (%r14,%r9,8), %xmm5     # rho
    movsd 8(%r14,%r9,8), %xmm6    # vx
    movsd 16(%r14,%r9,8), %xmm7   # vy
    movsd 24(%r14,%r9,8), %xmm8   # vz
    movsd 32(%r14,%r9,8), %xmm9   # e
    
    # Compute flux differences for each component
    mov %r10, %rax
    add $5, %rax
    
    # dflux_mass
    movsd (%r15,%r10,8), %xmm10
    movsd (%r15,%rax,8), %xmm11
    subsd %xmm10, %xmm11
    movsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    movsd %xmm11, -16(%rbp)       # store scaled dflux_mass
    
    # dflux_momx
    movsd 8(%r15,%r10,8), %xmm10
    movsd 8(%r15,%rax,8), %xmm11
    subsd %xmm10, %xmm11
    movsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    movsd %xmm11, -15(%rbp)
    
    # dflux_momy
    movsd 16(%r15,%r10,8), %xmm10
    movsd 16(%r15,%rax,8), %xmm11
    subsd %xmm10, %xmm11
    movsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    movsd %xmm11, -14(%rbp)
    
    # dflux_momz
    movsd 24(%r15,%r10,8), %xmm10
    movsd 24(%r15,%rax,8), %xmm11
    subsd %xmm10, %xmm11
    movsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    movsd %xmm11, -13(%rbp)
    
    # dflux_energy
    movsd 32(%r15,%r10,8), %xmm10
    movsd 32(%r15,%rax,8), %xmm11
    subsd %xmm10, %xmm11
    movsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    movsd %xmm11, -12(%rbp)
    
    # Reload s0 values
    movsd (%r13,%r9,8), %xmm0     # rho0
    movsd 8(%r13,%r9,8), %xmm1    # vx0
    movsd 16(%r13,%r9,8), %xmm2   # vy0
    movsd 24(%r13,%r9,8), %xmm3   # vz0
    movsd 32(%r13,%r9,8), %xmm4   # e0
    
    # Reload s values
    movsd (%r14,%r9,8), %xmm5     # rho
    movsd 8(%r14,%r9,8), %xmm6    # vx
    movsd 16(%r14,%r9,8), %xmm7   # vy
    movsd 24(%r14,%r9,8), %xmm8   # vz
    movsd 32(%r14,%r9,8), %xmm9   # e
    
    movsd -64(%rbp), %xmm10       # c1
    movsd -56(%rbp), %xmm11       # c2
    
    # new_mass = c1*rho0 + c2*rho - dflux_mass
    movsd %xmm0, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    subsd -16(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    maxsd %xmm13, %xmm12
    
    # Store new_rho temporarily
    movsd %xmm12, -16(%rbp)
    
    # new_momx = c1*(rho0*vx0) + c2*(rho*vx) - dflux_momx
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12        # rho0*vx0
    mulsd %xmm10, %xmm12       # c1*rho0*vx0
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13        # rho*vx
    mulsd %xmm11, %xmm13       # c2*rho*vx
    addsd %xmm13, %xmm12
    subsd -15(%rbp), %xmm12
    movsd %xmm12, -15(%rbp)
    
    # new_momy = c1*(rho0*vy0) + c2*(rho*vy) - dflux_momy
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    subsd -14(%rbp), %xmm12
    movsd %xmm12, -14(%rbp)
    
    # new_momz = c1*(rho0*vz0) + c2*(rho*vz) - dflux_momz
    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    subsd -13(%rbp), %xmm12
    movsd %xmm12, -13(%rbp)
    
    # new_energy = c1*(rho0*e0) + c2*(rho*e) - dflux_energy
    movsd %xmm0, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    subsd -12(%rbp), %xmm12
    movsd %xmm12, -12(%rbp)
    
    # Retrieve conserved values
    movsd -16(%rbp), %xmm0    # new_mass (new_rho)
    movsd -15(%rbp), %xmm1    # new_momx
    movsd -14(%rbp), %xmm2    # new_momy
    movsd -13(%rbp), %xmm3    # new_momz
    movsd -12(%rbp), %xmm4    # new_energy
    
    # Compute velocities: divide momenta by mass
    movsd %xmm1, %xmm5
    divsd %xmm0, %xmm5        # new_vx = new_momx / new_mass
    
    movsd %xmm2, %xmm6
    divsd %xmm0, %xmm6        # new_vy
    
    movsd %xmm3, %xmm7
    divsd %xmm0, %xmm7        # new_vz
    
    movsd %xmm4, %xmm8
    divsd %xmm0, %xmm8        # new_e
    
    movsd -24(%rbp), %xmm9
    maxsd %xmm9, %xmm8        # new_e >= smalle
    
    # Compute kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10      # vx^2
    movsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11      # vy^2
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11      # vz^2
    addsd %xmm11, %xmm10
    
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm11
    mulsd %xmm11, %xmm10      # 0.5*v_squared
    
    # new_ie = new_e - 0.5*v^2
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    movsd -24(%rbp), %xmm9
    maxsd %xmm9, %xmm11       # new_ie >= smalle
    
    # Store results
    movsd %xmm0, (%r14,%r9,8)      # new_rho
    movsd %xmm5, 8(%r14,%r9,8)     # new_vx
    movsd %xmm6, 16(%r14,%r9,8)    # new_vy
    movsd %xmm7, 24(%r14,%r9,8)    # new_vz
    movsd %xmm8, 32(%r14,%r9,8)    # new_e
    movsd %xmm11, 40(%r14,%r9,8)   # new_ie
    
    inc %r8
    jmp .cell_loop
    
.cell_loop_end:
    add $80, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
