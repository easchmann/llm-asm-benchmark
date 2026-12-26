.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    sub $64, %rsp
    
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # [rbp+16] = c3
    # [rbp+24] = smalldens
    # [rbp+32] = smalle
    
    # Save parameters on stack
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    
    # Load remaining parameters
    movsd 16(%rbp), %xmm4   # c3
    movsd 24(%rbp), %xmm5   # smalldens
    movsd 32(%rbp), %xmm6   # smalle
    
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute -c3 * dt/dx
    movsd -8(%rbp), %xmm7   # dt
    movsd -16(%rbp), %xmm8  # dx
    divsd %xmm8, %xmm7      # dt/dx
    movsd -40(%rbp), %xmm8  # c3
    mulsd %xmm8, %xmm7      # c3*dt/dx
    xorpd %xmm8, %xmm8
    subsd %xmm7, %xmm8      # -c3*dt/dx
    movsd %xmm8, -64(%rbp)  # save -c3*dt/dx
    
    xor %r10, %r10          # i = 0
    
.loop:
    cmp %rdi, %r10
    jge .done
    
    # Calculate array indices
    mov %r10, %r11
    imul $6, %r11           # r11 = 6*i
    mov %r10, %r12
    imul $5, %r12           # r12 = 5*i
    
    # Load s0 values
    movsd 0(%rsi,%r11,8), %xmm0     # rho_s0
    movsd 8(%rsi,%r11,8), %xmm1     # vx_s0
    movsd 16(%rsi,%r11,8), %xmm2    # vy_s0
    movsd 24(%rsi,%r11,8), %xmm3    # vz_s0
    movsd 32(%rsi,%r11,8), %xmm4    # e_total_s0
    
    # Save s0 values on stack
    movsd %xmm0, 0(%rsp)    # rho_s0
    movsd %xmm1, 8(%rsp)    # vx_s0
    movsd %xmm2, 16(%rsp)   # vy_s0
    movsd %xmm3, 24(%rsp)   # vz_s0
    movsd %xmm4, 32(%rsp)   # e_total_s0
    
    # Load s values
    movsd 0(%rdx,%r11,8), %xmm5     # rho_s
    movsd 8(%rdx,%r11,8), %xmm6     # vx_s
    movsd 16(%rdx,%r11,8), %xmm7    # vy_s
    movsd 24(%rdx,%r11,8), %xmm8    # vz_s
    movsd 32(%rdx,%r11,8), %xmm9    # e_total_s
    
    # Build conserved mass: c1*rho_s0 + c2*rho_s
    movsd %xmm0, %xmm10
    mulsd -24(%rbp), %xmm10         # c1*rho_s0
    movsd %xmm5, %xmm11
    mulsd -32(%rbp), %xmm11         # c2*rho_s
    addsd %xmm11, %xmm10            # mass
    movsd %xmm10, 40(%rsp)          # save mass
    
    # Build conserved px: c1*rho_s0*vx_s0 + c2*rho_s*vx_s
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10             # rho_s0*vx_s0
    mulsd -24(%rbp), %xmm10         # c1*rho_s0*vx_s0
    movsd %xmm5, %xmm11
    mulsd %xmm6, %xmm11             # rho_s*vx_s
    mulsd -32(%rbp), %xmm11         # c2*rho_s*vx_s
    addsd %xmm11, %xmm10            # px
    movsd %xmm10, 48(%rsp)          # save px
    
    # Build conserved py: c1*rho_s0*vy_s0 + c2*rho_s*vy_s
    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10             # rho_s0*vy_s0
    mulsd -24(%rbp), %xmm10         # c1*rho_s0*vy_s0
    movsd %xmm5, %xmm11
    mulsd %xmm7, %xmm11             # rho_s*vy_s
    mulsd -32(%rbp), %xmm11         # c2*rho_s*vy_s
    addsd %xmm11, %xmm10            # py
    movsd %xmm10, 56(%rsp)          # save py
    
    # Build conserved pz: c1*rho_s0*vz_s0 + c2*rho_s*vz_s
    movsd %xmm0, %xmm10
    mulsd %xmm3, %xmm10             # rho_s0*vz_s0
    mulsd -24(%rbp), %xmm10         # c1*rho_s0*vz_s0
    movsd %xmm5, %xmm11
    mulsd %xmm8, %xmm11             # rho_s*vz_s
    mulsd -32(%rbp), %xmm11         # c2*rho_s*vz_s
    addsd %xmm11, %xmm10            # pz
    
    # Save pz temporarily, we'll use xmm10 for energy
    sub $8, %rsp
    movsd %xmm10, 0(%rsp)           # save pz
    
    # Build conserved energy: c1*rho_s0*e_total_s0 + c2*rho_s*e_total_s
    movsd 0(%rbp), %xmm10           # rho_s0
    mulsd 32(%rsp), %xmm10          # rho_s0*e_total_s0 (note stack offset changed)
    mulsd -24(%rbp), %xmm10         # c1*rho_s0*e_total_s0
    movsd %xmm5, %xmm11
    mulsd %xmm9, %xmm11             # rho_s*e_total_s
    mulsd -32(%rbp), %xmm11         # c2*rho_s*e_total_s
    addsd %xmm11, %xmm10            # energy
    
    # Load flux values
    # Left face at face i: flux[5*i]
    movsd 0(%rcx,%r12,8), %xmm11    # flux[5*i+0]
    movsd 8(%rcx,%r12,8), %xmm12    # flux[5*i+1]
    movsd 16(%rcx,%r12,8), %xmm13   # flux[5*i+2]
    
    mov %r12, %r13
    add $5, %r13                    # r13 = 5*(i+1)
    
    movsd 24(%rcx,%r12,8), %xmm14   # flux[5*i+3]
    movsd 32(%rcx,%r12,8), %xmm15   # flux[5*i+4]
    
    # Right face at face i+1: flux[5*(i+1)]
    movsd 0(%rcx,%r13,8), %xmm0     # flux[5*(i+1)+0]
    movsd 8(%rcx,%r13,8), %xmm1     # flux[5*(i+1)+1]
    movsd 16(%rcx,%r13,8), %xmm2    # flux[5*(i+1)+2]
    movsd 24(%rcx,%r13,8), %xmm3    # flux[5*(i+1)+3]
    movsd 32(%rcx,%r13,8), %xmm4    # flux[5*(i+1)+4]
    
    # Compute flux differences: right - left
    subsd %xmm11, %xmm0             # flux_right[0] - flux_left[0]
    subsd %xmm12, %xmm1             # flux_right[1] - flux_left[1]
    subsd %xmm13, %xmm2             # flux_right[2] - flux_left[2]
    subsd %xmm14, %xmm3             # flux_right[3] - flux_left[3]
    subsd %xmm15, %xmm4             # flux_right[4] - flux_left[4]
    
    # Apply -c3*dt/dx
    movsd -64(%rbp), %xmm5          # -c3*dt/dx
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm2
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm4
    
    # Update conserved values
    movsd 40(%rsp), %xmm11          # mass
    addsd %xmm0, %xmm11             # mass += flux term
    movsd %xmm11, 40(%rsp)          # save updated mass
    
    movsd 48(%rsp), %xmm11          # px
    addsd %xmm1, %xmm11             # px += flux term
    movsd %xmm11, 48(%rsp)          # save updated px
    
    movsd 56(%rsp), %xmm11          # py
    addsd %xmm2, %xmm11             # py += flux term
    movsd %xmm11, 56(%rsp)          # save updated py
    
    movsd 0(%rsp), %xmm11           # pz (from earlier save)
    addsd %xmm3, %xmm11             # pz += flux term
    movsd %xmm11, 0(%rsp)           # save updated pz
    
    addsd %xmm4, %xmm10             # energy += flux term (xmm10 already has energy)
    movsd %xmm10, 8(%rsp)           # save updated energy
    
    # Get updated conserved values
    movsd 40(%rsp), %xmm6           # mass
    movsd 48(%rsp), %xmm7           # px
    movsd 56(%rsp), %xmm8           # py
    movsd 0(%rsp), %xmm9            # pz
    movsd 8(%rsp), %xmm10           # energy
    
    # New density: max(mass, smalldens)
    movsd %xmm6, %xmm11
    movsd -48(%rbp), %xmm12         # smalldens
    comisd %xmm12, %xmm11
    jae .use_mass1
    movsd %xmm12, %xmm11
.use_mass1:
    movsd %xmm11, 16(%rsp)          # save rho_new
    
    # New velocities
    movsd %xmm7, %xmm0
    divsd %xmm11, %xmm0             # vx_new = px / rho_new
    movsd %xmm0, 24(%rsp)           # save vx_new
    
    movsd %xmm8, %xmm0
    divsd %xmm11, %xmm0             # vy_new = py / rho_new
    movsd %xmm0, 32(%rsp)           # save vy_new
    
    movsd %xmm9, %xmm0
    divsd %xmm11, %xmm0             # vz_new = pz / rho_new
    movsd %xmm0, 40(%rsp)           # save vz_new
    
    # New total energy per mass: e_total_new = energy / rho_new, at least smalle
    movsd %xmm10, %xmm0
    divsd %xmm11, %xmm0             # energy / rho_new
    movsd -56(%rbp), %xmm1          # smalle
    comisd %xmm1, %xmm0
    jae .use_energy1
    movsd %xmm1, %xmm0
.use_energy1:
    movsd %xmm0, 48(%rsp)           # save e_total_new
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd 24(%rsp), %xmm2           # vx_new
    mulsd %xmm2, %xmm2              # vx_new^2
    movsd 32(%rsp), %xmm3           # vy_new
    mulsd %xmm3, %xmm3              # vy_new^2
    addsd %xmm3, %xmm2
    movsd 40(%rsp), %xmm4           # vz_new
    mulsd %xmm4, %xmm4              # vz_new^2
    addsd %xmm4, %xmm2              # v_squared
    
    movsd %xmm2, %xmm3
    mulsd .LC0(%rip), %xmm3         # 0.5 * v_squared
    
    # Internal energy: e_total - 0.5*v_squared, at least smalle
    movsd 48(%rsp), %xmm4           # e_total_new
    subsd %xmm3, %xmm4              # e_internal = e_total - 0.5*v_squared
    movsd -56(%rbp), %xmm5          # smalle
    comisd %xmm5, %xmm4
    jae .use_internal1
    movsd %xmm5, %xmm4
.use_internal1:
    movsd %xmm4, 56(%rsp)           # save e_internal_new
    
    # Store results in s[6*i] through s[6*i+5]
    mov %r11, %r12
    imul $8, %r12                   # r12 = 6*i*8
    
    movsd 16(%rsp), %xmm0           # rho_new
    movsd %xmm0, 0(%rdx,%r12)       # s[6*i+0]
    
    movsd 24(%rsp), %xmm1           # vx_new
    movsd %xmm1, 8(%rdx,%r12)       # s[6*i+1]
    
    movsd 32(%rsp), %xmm2           # vy_new
    movsd %xmm2, 16(%rdx,%r12)      # s[6*i+2]
    
    movsd 40(%rsp), %xmm3           # vz_new
    movsd %xmm3, 24(%rdx,%r12)      # s[6*i+3]
    
    movsd 48(%rsp), %xmm4           # e_total_new
    movsd %xmm4, 32(%rdx,%r12)      # s[6*i+4]
    
    movsd 56(%rsp), %xmm5           # e_internal_new
    movsd %xmm5, 40(%rdx,%r12)      # s[6*i+5]
    
    add $8, %rsp                    # pop pz/energy space
    
    inc %r10
    jmp .loop
    
.done:
    add $64, %rsp
    pop %r13
    pop %r12
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
