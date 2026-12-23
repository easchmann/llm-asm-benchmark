.global spark_rkupdate

.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # s0
    mov %rdx, %r14            # s
    mov %rcx, %r15            # flux
    
    movsd %xmm0, (%rsp)       # dt
    movsd %xmm1, 8(%rsp)      # dx
    movsd %xmm2, 16(%rsp)     # c1
    movsd %xmm3, 24(%rsp)     # c2
    movsd %xmm4, 32(%rsp)     # c3
    
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    movsd %xmm5, 40(%rsp)     # c3dt/dx
    
    movsd 16(%rbp), %xmm6     # smalldens
    movsd 24(%rbp), %xmm7     # smalle
    movsd %xmm6, 48(%rsp)
    movsd %xmm7, 56(%rsp)
    
    xor %r8d, %r8d
    
.cell_loop:
    cmp %r12, %r8
    jge .cell_loop_end
    
    mov %r8, %r9
    imul $6, %r9
    mov %r8, %r10
    imul $5, %r10
    
    # Load s0 values
    movsd (%r13,%r9,8), %xmm0
    movsd 8(%r13,%r9,8), %xmm1
    movsd 16(%r13,%r9,8), %xmm2
    movsd 24(%r13,%r9,8), %xmm3
    movsd 32(%r13,%r9,8), %xmm4
    
    # Load s values
    movsd (%r14,%r9,8), %xmm8
    movsd 8(%r14,%r9,8), %xmm9
    movsd 16(%r14,%r9,8), %xmm10
    movsd 24(%r14,%r9,8), %xmm11
    movsd 32(%r14,%r9,8), %xmm12
    
    # Store U0 conserved values temporarily
    # U0_mass = rho0
    movsd %xmm0, 64(%rsp)
    
    # U0_momx = rho0 * vx0
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 72(%rsp)
    
    # U0_momy = rho0 * vy0
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 80(%rsp)
    
    # U0_momz = rho0 * vz0
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 88(%rsp)
    
    # Load flux at face i
    movsd (%r15,%r10,8), %xmm0     # flux_mass_left
    movsd 8(%r15,%r10,8), %xmm1    # flux_momx_left
    movsd 16(%r15,%r10,8), %xmm2   # flux_momy_left
    movsd 24(%r15,%r10,8), %xmm3   # flux_momz_left
    movsd 32(%r15,%r10,8), %xmm5   # flux_energy_left
    
    # Load flux at face i+1
    add $5, %r10
    movsd (%r15,%r10,8), %xmm6     # flux_mass_right
    movsd 8(%r15,%r10,8), %xmm7    # flux_momx_right
    
    # Compute U conserved for current cell
    # U_mass = rho
    movsd %xmm8, %xmm13
    
    # U_momx = rho * vx
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    
    # U_momy = rho * vy
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    
    # U_momz = rho * vz
    movsd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    
    # U_energy = rho * e
    movsd %xmm8, %xmm11
    mulsd %xmm12, %xmm11
    
    # Load remaining fluxes
    movsd 16(%r15,%r10,8), %xmm8   # flux_momy_right
    movsd 24(%r15,%r10,8), %xmm9   # flux_momz_right
    movsd 32(%r15,%r10,8), %xmm10  # flux_energy_right
    
    # Compute flux differences
    subsd %xmm1, %xmm7         # flux_momx_right - flux_momx_left
    subsd %xmm2, %xmm8         # flux_momy_right - flux_momy_left
    subsd %xmm3, %xmm9         # flux_momz_right - flux_momz_left
    subsd %xmm5, %xmm10        # flux_energy_right - flux_energy_left
    subsd %xmm0, %xmm6         # flux_mass_right - flux_mass_left (xmm0 now has momz)
    
    # Multiply flux differences by c3*dt/dx
    movsd 40(%rsp), %xmm1
    
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm6         # scaled flux_mass
    
    movsd %xmm7, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm7         # scaled flux_momx
    
    movsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm8         # scaled flux_momy
    
    movsd %xmm9, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm9         # scaled flux_momz
    
    movsd %xmm10, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm10        # scaled flux_energy
    
    # Update conserved: new = c1*U0 + c2*U - c3*dt/dx*dflux
    movsd 16(%rsp), %xmm0      # c1
    movsd 24(%rsp), %xmm1      # c2
    
    # new_mass = c1*U0_mass + c2*U_mass - flux_mass
    movsd 64(%rsp), %xmm2      # U0_mass
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm13, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    subsd %xmm6, %xmm3
    movsd 48(%rsp), %xmm2
    maxsd %xmm2, %xmm3         # new_mass >= smalldens
    movsd %xmm3, 64(%rsp)      # save new_mass
    
    # new_momx = c1*U0_momx + c2*U_momx - flux_momx
    movsd 72(%rsp), %xmm2      # U0_momx
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm14, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd %xmm7, %xmm4
    movsd %xmm4, 72(%rsp)      # save new_momx
    
    # new_momy = c1*U0_momy + c2*U_momy - flux_momy
    movsd 80(%rsp), %xmm2      # U0_momy
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm15, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd %xmm8, %xmm4
    movsd %xmm4, 80(%rsp)      # save new_momy
    
    # new_momz = c1*U0_momz + c2*U_momz - flux_momz
    movsd 88(%rsp), %xmm2      # U0_momz
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm0, %xmm5         # reuse xmm0, need U_momz
    mov %r8, %r11
    imul $6, %r11
    movsd 24(%r14,%r11,8), %xmm5   # get U_momz from s
    mov %r8, %rax
    imul $6, %rax
    movsd 24(%r14,%rax,8), %xmm5
    imul $8, %rax
    
    # Actually, let me reload U_momz properly
    mov %r8, %r11
    imul $6, %r11
    movsd 24(%r14,%r11,8), %xmm5   # U_momz  
    mulsd %xmm1, %xmm5
    movsd 88(%rsp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm5, %xmm4
    subsd %xmm9, %xmm4
    movsd %xmm4, 88(%rsp)      # save new_momz
    
    # new_energy = c1*U0_energy + c2*U_energy - flux_energy
    movsd 32(%r13,%r11,8), %xmm2   # U0_energy
    movsd %xmm2, %xmm4
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm4
    movsd 32(%r14,%r11,8), %xmm5   # U_energy
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    subsd %xmm10, %xmm4
    movsd %xmm4, 96(%rsp)      # save new_energy
    
    # Compute new velocities
    movsd 64(%rsp), %xmm0      # new_mass
    movsd 72(%rsp), %xmm1      # new_momx
    divsd %xmm0, %xmm1         # new_vx
    
    movsd 80(%rsp), %xmm2      # new_momy
    divsd %xmm0, %xmm2         # new_vy
    
    movsd 88(%rsp), %xmm3      # new_momz
    divsd %xmm0, %xmm3         # new_vz
    
    movsd 96(%rsp), %xmm4      # new_energy
    divsd %xmm0, %xmm4         # new_e
    movsd 56(%rsp), %xmm5
    maxsd %xmm5, %xmm4         # new_e >= smalle
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6         # vx^2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7         # vy^2
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7         # vz^2
    addsd %xmm7, %xmm6
    
    # Multiply by 0.5
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm7
    mulsd %xmm7, %xmm6         # 0.5 * v_squared
    
    # new_ie = new_e - 0.5*v^2
    movsd %xmm4, %xmm8
    subsd %xmm6, %xmm8
    movsd 56(%rsp), %xmm5
    maxsd %xmm5, %xmm8         # new_ie >= smalle
    
    # Store results
    mov %r8, %r11
    imul $6, %r11
    
    movsd %xmm0, (%r14,%r11,8)      # new_rho
    movsd %xmm1, 8(%r14,%r11,8)     # new_vx
    movsd %xmm2, 16(%r14,%r11,8)    # new_vy
    movsd %xmm3, 24(%r14,%r11,8)    # new_vz
    movsd %xmm4, 32(%r14,%r11,8)    # new_e
    movsd %xmm8, 40(%r14,%r11,8)    # new_ie
    
    inc %r8
    jmp .cell_loop
    
.cell_loop_end:
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
