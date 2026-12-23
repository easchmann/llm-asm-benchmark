.global spark_rkupdate

.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    # Arguments in registers (System V AMD64 ABI):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # Stack: [rbp+16] = smalldens, [rbp+24] = smalle
    
    # Save parameters on stack for later use
    movsd %xmm0, -8(%rbp)     # dt
    movsd %xmm1, -16(%rbp)    # dx
    movsd %xmm2, -24(%rbp)    # c1
    movsd %xmm3, -32(%rbp)    # c2
    movsd %xmm4, -40(%rbp)    # c3
    movsd 16(%rbp), -48(%rbp) # smalldens
    movsd 24(%rbp), -56(%rbp) # smalle
    
    # Precompute c3 * dt / dx
    movsd -40(%rbp), %xmm5    # c3
    mulsd -8(%rbp), %xmm5     # c3 * dt
    divsd -16(%rbp), %xmm5    # c3 * dt / dx
    movsd %xmm5, -64(%rbp)    # store for later use
    
    # Loop counter
    xor %r8d, %r8d            # i = 0
    
.cell_loop:
    cmp %rdi, %r8
    jge .cell_loop_end
    
    # Compute indices
    mov %r8, %r9
    imul $6, %r9              # 6*i for s0 and s
    mov %r8, %r10
    imul $5, %r10             # 5*i for flux
    
    # Load s0[6*i+0..4]
    movsd (%rsi,%r9,8), %xmm0     # rho0
    movsd 8(%rsi,%r9,8), %xmm1    # vx0
    movsd 16(%rsi,%r9,8), %xmm2   # vy0
    movsd 24(%rsi,%r9,8), %xmm3   # vz0
    movsd 32(%rsi,%r9,8), %xmm4   # e0 (total energy per mass)
    
    # Load s[6*i+0..4]
    movsd (%rdx,%r9,8), %xmm5     # rho
    movsd 8(%rdx,%r9,8), %xmm6    # vx
    movsd 16(%rdx,%r9,8), %xmm7   # vy
    movsd 24(%rdx,%r9,8), %xmm8   # vz
    movsd 32(%rdx,%r9,8), %xmm9   # e (total energy per mass)
    
    # Load flux[5*i..5*(i+1)]
    movsd (%rcx,%r10,8), %xmm10       # flux_left[0] mass
    movsd 8(%rcx,%r10,8), %xmm11      # flux_left[1] momx
    movsd 16(%rcx,%r10,8), %xmm12     # flux_left[2] momy
    movsd 24(%rcx,%r10,8), %xmm13     # flux_left[3] momz
    movsd 32(%rcx,%r10,8), %xmm14     # flux_left[4] energy
    
    mov %r10, %rax
    add $5, %rax               # 5*(i+1)
    
    # Load flux[5*(i+1)..5*(i+2)]
    movsd (%rcx,%rax,8), %xmm15       # flux_right[0] mass
    
    # Compute conserved values from s0
    # cons0_mass = rho0
    # cons0_momx = rho0 * vx0
    # cons0_momy = rho0 * vy0
    # cons0_momz = rho0 * vz0
    # cons0_energy = rho0 * e0
    
    movsd %xmm0, -72(%rbp)    # temp: rho0
    movsd %xmm1, -80(%rbp)    # temp: vx0
    movsd %xmm2, -88(%rbp)    # temp: vy0
    movsd %xmm3, -96(%rbp)    # temp: vz0
    movsd %xmm4, -104(%rbp)   # temp: e0
    
    movsd %xmm5, -112(%rbp)   # temp: rho
    movsd %xmm6, -120(%rbp)   # temp: vx
    movsd %xmm7, -128(%rbp)   # temp: vy
    
    # Compute flux differences
    subsd %xmm10, %xmm15      # dflux_mass = flux_right[0] - flux_left[0]
    movsd 8(%rcx,%rax,8), %xmm10
    subsd %xmm11, %xmm10      # dflux_momx
    movsd 16(%rcx,%rax,8), %xmm11
    subsd %xmm12, %xmm11      # dflux_momy
    movsd 24(%rcx,%rax,8), %xmm12
    subsd %xmm13, %xmm12      # dflux_momz
    movsd 32(%rcx,%rax,8), %xmm13
    subsd %xmm14, %xmm13      # dflux_energy
    
    # Multiply flux differences by c3*dt/dx
    movsd -64(%rbp), %xmm14
    mulsd %xmm14, %xmm15
    mulsd %xmm14, %xmm10
    mulsd %xmm14, %xmm11
    mulsd %xmm14, %xmm12
    mulsd %xmm14, %xmm13
    
    # Store scaled flux differences
    movsd %xmm15, -72(%rbp)
    movsd %xmm10, -80(%rbp)
    movsd %xmm11, -88(%rbp)
    movsd %xmm12, -96(%rbp)
    movsd %xmm13, -104(%rbp)
    
    # Reload conserved values and compute updates
    movsd -72(%rbp), %xmm0    # rho0
    movsd -80(%rbp), %xmm1    # vx0 (actually scaled dflux_mass)
    movsd -88(%rbp), %xmm2    # vy0 (actually scaled dflux_momx)
    movsd -96(%rbp), %xmm3    # vz0 (actually scaled dflux_momy)
    movsd -104(%rbp), %xmm4   # e0 (actually scaled dflux_momz)
    
    # Reload flux data
    movsd -112(%rbp), %xmm5   # rho
    movsd -120(%rbp), %xmm6   # vx
    movsd -128(%rbp), %xmm7   # vy
    
    # Reload remaining values
    movsd 24(%rdx,%r9,8), %xmm8   # vz
    movsd 32(%rdx,%r9,8), %xmm9   # e
    
    # Load s0 again for calculations
    movsd (%rsi,%r9,8), %xmm10    # rho0
    movsd 8(%rsi,%r9,8), %xmm11   # vx0
    movsd 16(%rsi,%r9,8), %xmm12  # vy0
    movsd 24(%rsi,%r9,8), %xmm13  # vz0
    movsd 32(%rsi,%r9,8), %xmm14  # e0
    
    movsd (%rdx,%r9,8), %xmm15    # rho (s)
    
    # new_mass = c1*rho0 + c2*rho - scaled_dflux_mass
    movsd -24(%rbp), %xmm0   # c1
    movsd -32(%rbp), %xmm1   # c2
    
    movsd %xmm10, %xmm2      # rho0
    mulsd %xmm0, %xmm2       # c1*rho0
    
    movsd %xmm15, %xmm3      # rho (s)
    mulsd %xmm1, %xmm3       # c2*rho
    
    addsd %xmm3, %xmm2       # c1*rho0 + c2*rho
    
    movsd (%rcx,%r10,8), %xmm3     # flux_left mass
    movsd (%rcx,%rax,8), %xmm4     # flux_right mass
    subsd %xmm3, %xmm4             # dflux_mass
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm4             # c3*dt/dx * dflux_mass
    
    subsd %xmm4, %xmm2             # new_mass
    movsd -48(%rbp), %xmm5         # smalldens
    maxsd %xmm5, %xmm2
    
    movsd %xmm2, -72(%rbp)         # store new_rho
    
    # Similar for momentum components
    movsd 8(%rsi,%r9,8), %xmm3     # vx0
    mulsd %xmm10, %xmm3            # rho0*vx0
    mulsd %xmm0, %xmm3             # c1*rho0*vx0
    
    movsd 8(%rdx,%r9,8), %xmm4     # vx (s)
    mulsd %xmm15, %xmm4            # rho*vx
    mulsd %xmm1, %xmm4             # c2*rho*vx
    
    addsd %xmm4, %xmm3             # c1*rho0*vx0 + c2*rho*vx
    
    movsd 8(%rcx,%r10,8), %xmm4    # flux_left momx
    movsd 8(%rcx,%rax,8), %xmm5    # flux_right momx
    subsd %xmm4, %xmm5             # dflux_momx
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm5             # c3*dt/dx * dflux_momx
    subsd %xmm5, %xmm3
    movsd %xmm3, -80(%rbp)         # store new_momx
    
    # new_momy
    movsd 16(%rsi,%r9,8), %xmm3    # vy0
    mulsd %xmm10, %xmm3            # rho0*vy0
    mulsd %xmm0, %xmm3             # c1*rho0*vy0
    
    movsd 16(%rdx,%r9,8), %xmm4    # vy (s)
    mulsd %xmm15, %xmm4            # rho*vy
    mulsd %xmm1, %xmm4             # c2*rho*vy
    
    addsd %xmm4, %xmm3
    
    movsd 16(%rcx,%r10,8), %xmm4
    movsd 16(%rcx,%rax,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm3, -88(%rbp)
    
    # new_momz
    movsd 24(%rsi,%r9,8), %xmm3    # vz0
    mulsd %xmm10, %xmm3            # rho0*vz0
    mulsd %xmm0, %xmm3             # c1*rho0*vz0
    
    movsd 24(%rdx,%r9,8), %xmm4    # vz (s)
    mulsd %xmm15, %xmm4            # rho*vz
    mulsd %xmm1, %xmm4             # c2*rho*vz
    
    addsd %xmm4, %xmm3
    
    movsd 24(%rcx,%r10,8), %xmm4
    movsd 24(%rcx,%rax,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm3, -96(%rbp)
    
    # new_energy
    movsd 32(%rsi,%r9,8), %xmm3    # e0
    mulsd %xmm10, %xmm3            # rho0*e0
    mulsd %xmm0, %xmm3             # c1*rho0*e0
    
    movsd 32(%rdx,%r9,8), %xmm4    # e (s)
    mulsd %xmm15, %xmm4            # rho*e
    mulsd %xmm1, %xmm4             # c2*rho*e
    
    addsd %xmm4, %xmm3
    
    movsd 32(%rcx,%r10,8), %xmm4
    movsd 32(%rcx,%rax,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm3
    movsd -56(%rbp), %xmm4         # smalle
    maxsd %xmm4, %xmm3
    movsd %xmm3, -104(%rbp)
    
    # Compute velocities and energies
    movsd -72(%rbp), %xmm0         # new_rho
    movsd -80(%rbp), %xmm1         # new_momx
    movsd -88(%rbp), %xmm2         # new_momy
    movsd -96(%rbp), %xmm3         # new_momz
    movsd -104(%rbp), %xmm4        # new_energy
    
    # new_vx = new_momx / new_rho
    movsd %xmm1, %xmm5
    divsd %xmm0, %xmm5
    
    # new_vy = new_momy / new_rho
    movsd %xmm2, %xmm6
    divsd %xmm0, %xmm6
    
    # new_vz = new_momz / new_rho
    movsd %xmm3, %xmm7
    divsd %xmm0, %xmm7
    
    # new_e = new_energy / new_rho
    movsd %xmm4, %xmm8
    divsd %xmm0, %xmm8
    movsd -56(%rbp), %xmm9        # smalle
    maxsd %xmm9, %xmm8
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10           # vx^2
    movsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11           # vy^2
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11           # vz^2
    addsd %xmm11, %xmm10
    
    # Multiply by 0.5
    mov $0x3fe0000000000000, %r11
    movq %r11, %xmm11
    mulsd %xmm11, %xmm10
    
    # new_ie = new_e - 0.5*v^2
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    movsd -56(%rbp), %xmm12        # smalle
    maxsd %xmm12, %xmm11
    
    # Store results: s[6*i+0..5]
    movsd %xmm0, (%rdx,%r9,8)      # new_rho
    movsd %xmm5, 8(%rdx,%r9,8)     # new_vx
    movsd %xmm6, 16(%rdx,%r9,8)    # new_vy
    movsd %xmm7, 24(%rdx,%r9,8)    # new_vz
    movsd %xmm8, 32(%rdx,%r9,8)    # new_e
    movsd %xmm11, 40(%rdx,%r9,8)   # new_ie
    
    inc %r8
    jmp .cell_loop
    
.cell_loop_end:
    add $128, %rsp
    pop %rbp
    ret
