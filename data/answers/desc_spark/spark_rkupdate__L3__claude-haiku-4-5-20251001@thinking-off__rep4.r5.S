.globl spark_rkupdate

.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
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
    
    # Save parameters on stack
    movsd %xmm0, -8(%rbp)     # dt
    movsd %xmm1, -16(%rbp)    # dx
    movsd %xmm2, -24(%rbp)    # c1
    movsd %xmm3, -32(%rbp)    # c2
    movsd %xmm4, -40(%rbp)    # c3
    movsd 16(%rbp), %xmm5
    movsd %xmm5, -48(%rbp)    # smalldens
    movsd 24(%rbp), %xmm5
    movsd %xmm5, -56(%rbp)    # smalle
    
    # Precompute c3 * dt / dx
    movsd -40(%rbp), %xmm5    # c3
    mulsd -8(%rbp), %xmm5     # c3 * dt
    divsd -16(%rbp), %xmm5    # c3 * dt / dx
    movsd %xmm5, -64(%rbp)    # store for later use
    
    # 0.5 constant for kinetic energy
    movq $0x3fe0000000000000, %r15
    movq %r15, %xmm5
    movsd %xmm5, -72(%rbp)    # 0.5
    
    xor %r8d, %r8d            # i = 0
    
.cell_loop:
    cmp %rdi, %r8
    jge .cell_loop_end
    
    # Compute indices
    mov %r8, %r9
    imul $6, %r9              # 6*i for s0 and s
    mov %r8, %r10
    imul $5, %r10             # 5*i for flux
    
    # Load s0 values
    movsd (%rsi,%r9,8), %xmm0     # rho0
    movsd 8(%rsi,%r9,8), %xmm1    # vx0
    movsd 16(%rsi,%r9,8), %xmm2   # vy0
    movsd 24(%rsi,%r9,8), %xmm3   # vz0
    movsd 32(%rsi,%r9,8), %xmm4   # e0
    
    # Load s values
    movsd (%rdx,%r9,8), %xmm5     # rho_s
    movsd 8(%rdx,%r9,8), %xmm6    # vx_s
    movsd 16(%rdx,%r9,8), %xmm7   # vy_s
    movsd 24(%rdx,%r9,8), %xmm8   # vz_s
    movsd 32(%rdx,%r9,8), %xmm9   # e_s
    
    # Compute conserved values from s0
    # Store rho0*vx0, rho0*vy0, rho0*vz0, rho0*e0
    movsd %xmm0, -80(%rbp)    # rho0
    movsd %xmm1, -88(%rbp)    # vx0
    movsd %xmm2, -96(%rbp)    # vy0
    movsd %xmm3, -104(%rbp)   # vz0
    movsd %xmm4, -112(%rbp)   # e0
    
    movsd %xmm5, -120(%rbp)   # rho_s
    movsd %xmm6, -128(%rbp)   # vx_s
    movsd %xmm7, -136(%rbp)   # vy_s
    movsd %xmm8, -144(%rbp)   # vz_s
    movsd %xmm9, -152(%rbp)   # e_s
    
    # Compute c1*rho0_conserved
    movsd -24(%rbp), %xmm10   # c1
    movsd -80(%rbp), %xmm11   # rho0
    mulsd %xmm11, %xmm10      # c1*rho0
    movsd %xmm10, -160(%rbp)
    
    movsd -24(%rbp), %xmm10   # c1
    movsd -80(%rbp), %xmm11   # rho0
    movsd -88(%rbp), %xmm12   # vx0
    mulsd %xmm11, %xmm12      # rho0*vx0
    mulsd %xmm10, %xmm12      # c1*rho0*vx0
    movsd %xmm12, -168(%rbp)
    
    movsd -24(%rbp), %xmm10   # c1
    movsd -80(%rbp), %xmm11   # rho0
    movsd -96(%rbp), %xmm12   # vy0
    mulsd %xmm11, %xmm12      # rho0*vy0
    mulsd %xmm10, %xmm12      # c1*rho0*vy0
    movsd %xmm12, -176(%rbp)
    
    movsd -24(%rbp), %xmm10   # c1
    movsd -80(%rbp), %xmm11   # rho0
    movsd -104(%rbp), %xmm12  # vz0
    mulsd %xmm11, %xmm12      # rho0*vz0
    mulsd %xmm10, %xmm12      # c1*rho0*vz0
    movsd %xmm12, -184(%rbp)
    
    movsd -24(%rbp), %xmm10   # c1
    movsd -80(%rbp), %xmm11   # rho0
    movsd -112(%rbp), %xmm12  # e0
    mulsd %xmm11, %xmm12      # rho0*e0
    mulsd %xmm10, %xmm12      # c1*rho0*e0
    movsd %xmm12, -192(%rbp)
    
    # Compute c2*rho_s_conserved
    movsd -32(%rbp), %xmm10   # c2
    movsd -120(%rbp), %xmm11  # rho_s
    mulsd %xmm11, %xmm10      # c2*rho_s
    movsd %xmm10, -200(%rbp)
    
    movsd -32(%rbp), %xmm10   # c2
    movsd -120(%rbp), %xmm11  # rho_s
    movsd -128(%rbp), %xmm12  # vx_s
    mulsd %xmm11, %xmm12      # rho_s*vx_s
    mulsd %xmm10, %xmm12      # c2*rho_s*vx_s
    movsd %xmm12, -208(%rbp)
    
    movsd -32(%rbp), %xmm10   # c2
    movsd -120(%rbp), %xmm11  # rho_s
    movsd -136(%rbp), %xmm12  # vy_s
    mulsd %xmm11, %xmm12      # rho_s*vy_s
    mulsd %xmm10, %xmm12      # c2*rho_s*vy_s
    movsd %xmm12, -216(%rbp)
    
    movsd -32(%rbp), %xmm10   # c2
    movsd -120(%rbp), %xmm11  # rho_s
    movsd -144(%rbp), %xmm12  # vz_s
    mulsd %xmm11, %xmm12      # rho_s*vz_s
    mulsd %xmm10, %xmm12      # c2*rho_s*vz_s
    movsd %xmm12, -224(%rbp)
    
    movsd -32(%rbp), %xmm10   # c2
    movsd -120(%rbp), %xmm11  # rho_s
    movsd -152(%rbp), %xmm12  # e_s
    mulsd %xmm11, %xmm12      # rho_s*e_s
    mulsd %xmm10, %xmm12      # c2*rho_s*e_s
    movsd %xmm12, -232(%rbp)
    
    # Load flux left and right
    mov %r10, %rax
    imul $8, %rax              # offset for flux array
    
    # Load left face fluxes (face i)
    movsd (%rcx,%rax), %xmm10       # flux_left[0] mass
    movsd 8(%rcx,%rax), %xmm11      # flux_left[1] momx
    movsd 16(%rcx,%rax), %xmm12     # flux_left[2] momy
    movsd 24(%rcx,%rax), %xmm13     # flux_left[3] momz
    movsd 32(%rcx,%rax), %xmm14     # flux_left[4] energy
    
    # Load right face fluxes (face i+1)
    movsd 40(%rcx,%rax), %xmm0      # flux_right[0] mass
    movsd 48(%rcx,%rax), %xmm1      # flux_right[1] momx
    movsd 56(%rcx,%rax), %xmm2      # flux_right[2] momy
    movsd 64(%rcx,%rax), %xmm3      # flux_right[3] momz
    movsd 72(%rcx,%rax), %xmm4      # flux_right[4] energy
    
    # Compute flux differences and scale by c3*dt/dx
    movsd -64(%rbp), %xmm5   # c3*dt/dx
    
    subsd %xmm10, %xmm0     # dflux_mass
    mulsd %xmm5, %xmm0
    movsd %xmm0, -240(%rbp)
    
    subsd %xmm11, %xmm1     # dflux_momx
    mulsd %xmm5, %xmm1
    movsd %xmm1, -248(%rbp)
    
    subsd %xmm12, %xmm2     # dflux_momy
    mulsd %xmm5, %xmm2
    movsd %xmm2, -256(%rbp)
    
    subsd %xmm13, %xmm3     # dflux_momz
    mulsd %xmm5, %xmm3
    movsd %xmm3, -264(%rbp)
    
    subsd %xmm14, %xmm4     # dflux_energy
    mulsd %xmm5, %xmm4
    movsd %xmm4, -272(%rbp)
    
    # Combine: c1*cons0 + c2*cons_s - scaled_dflux
    # new_mass
    movsd -160(%rbp), %xmm0  # c1*rho0
    movsd -200(%rbp), %xmm1  # c2*rho_s
    addsd %xmm1, %xmm0       # c1*rho0 + c2*rho_s
    movsd -240(%rbp), %xmm1  # scaled_dflux_mass
    subsd %xmm1, %xmm0       # new_mass
    movsd -48(%rbp), %xmm1   # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)  # new_rho
    
    # new_momx
    movsd -168(%rbp), %xmm0  # c1*rho0*vx0
    movsd -208(%rbp), %xmm1  # c2*rho_s*vx_s
    addsd %xmm1, %xmm0
    movsd -248(%rbp), %xmm1  # scaled_dflux_momx
    subsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)  # new_momx
    
    # new_momy
    movsd -176(%rbp), %xmm0  # c1*rho0*vy0
    movsd -216(%rbp), %xmm1  # c2*rho_s*vy_s
    addsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1  # scaled_dflux_momy
    subsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)  # new_momy
    
    # new_momz
    movsd -184(%rbp), %xmm0  # c1*rho0*vz0
    movsd -224(%rbp), %xmm1  # c2*rho_s*vz_s
    addsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm1  # scaled_dflux_momz
    subsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)  # new_momz
    
    # new_energy
    movsd -192(%rbp), %xmm0  # c1*rho0*e0
    movsd -232(%rbp), %xmm1  # c2*rho_s*e_s
    addsd %xmm1, %xmm0
    movsd -272(%rbp), %xmm1  # scaled_dflux_energy
    subsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1   # smalle
    maxsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)  # new_energy
    
    # Compute velocities and energies
    movsd -280(%rbp), %xmm0  # new_rho
    movsd -288(%rbp), %xmm1  # new_momx
    movsd -296(%rbp), %xmm2  # new_momy
    movsd -304(%rbp), %xmm3  # new_momz
    movsd -312(%rbp), %xmm4  # new_energy
    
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
    movsd -56(%rbp), %xmm9   # smalle
    maxsd %xmm9, %xmm8
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10     # vx^2
    movsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11     # vy^2
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11     # vz^2
    addsd %xmm11, %xmm10
    
    movsd -72(%rbp), %xmm11  # 0.5
    mulsd %xmm11, %xmm10
    
    # new_ie = new_e - 0.5*v^2
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    movsd -56(%rbp), %xmm12  # smalle
    maxsd %xmm12, %xmm11
    
    # Store results
    mov %r8, %r9
    imul $6, %r9              # 6*i for s
    
    movsd %xmm0, (%rdx,%r9,8)      # new_rho
    movsd %xmm5, 8(%rdx,%r9,8)     # new_vx
    movsd %xmm6, 16(%rdx,%r9,8)    # new_vy
    movsd %xmm7, 24(%rdx,%r9,8)    # new_vz
    movsd %xmm8, 32(%rdx,%r9,8)    # new_e
    movsd %xmm11, 40(%rdx,%r9,8)   # new_ie
    
    inc %r8
    jmp .cell_loop
    
.cell_loop_end:
    add $256, %rsp
    pop %rbp
    ret
