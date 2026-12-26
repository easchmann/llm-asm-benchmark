.text
.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # Arguments:
    # rdi: n
    # rsi: s0
    # rdx: s
    # rcx: flux
    # xmm0: dt
    # xmm1: dx
    # xmm2: c1
    # xmm3: c2
    # xmm4: c3
    # xmm5: smalldens
    # xmm6: smalle
    
    # Save parameters on stack
    movsd %xmm0, -40(%rbp)   # dt
    movsd %xmm1, -32(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -16(%rbp)   # c2
    movsd %xmm4, -8(%rbp)    # c3
    movsd %xmm5, (%rsp)      # smalldens
    movsd %xmm6, 8(%rsp)     # smalle
    
    # Compute dt/dx in xmm7
    movsd -40(%rbp), %xmm7
    divsd -32(%rbp), %xmm7
    
    xor %r8, %r8             # i = 0
    
.Lcell_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    # Compute cell index offsets
    mov %r8, %r9
    imul $6, %r9             # r9 = 6*i (for s0 and s, in doubles)
    mov %r8, %r10
    imul $5, %r10            # r10 = 5*i (for flux, in doubles)
    
    # Load s0 values
    movsd (%rsi,%r9,8), %xmm0      # rho_s0
    movsd 8(%rsi,%r9,8), %xmm1     # vx_s0
    movsd 16(%rsi,%r9,8), %xmm2    # vy_s0
    movsd 24(%rsi,%r9,8), %xmm3    # vz_s0
    movsd 32(%rsi,%r9,8), %xmm4    # E_s0
    
    # Compute conserved values from s0
    movsd %xmm0, %xmm8      # mass_s0 = rho_s0
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm11, %xmm9     # px_s0 = rho_s0 * vx_s0
    
    movsd %xmm2, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm11, %xmm10    # py_s0 = rho_s0 * vy_s0
    
    movsd %xmm3, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm11, %xmm12    # pz_s0 = rho_s0 * vz_s0
    
    movsd %xmm4, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm11, %xmm13    # energy_s0 = rho_s0 * E_s0
    
    # Load s values
    movsd (%rdx,%r9,8), %xmm0      # rho_s
    movsd 8(%rdx,%r9,8), %xmm1     # vx_s
    movsd 16(%rdx,%r9,8), %xmm2    # vy_s
    movsd 24(%rdx,%r9,8), %xmm3    # vz_s
    movsd 32(%rdx,%r9,8), %xmm4    # E_s
    
    # Compute conserved values from s and combine with s0 values
    movsd -24(%rbp), %xmm11 # c1
    movsd -16(%rbp), %xmm14 # c2
    
    # mass = c1 * mass_s0 + c2 * mass_s
    movsd %xmm8, %xmm15
    mulsd %xmm11, %xmm15    # c1 * mass_s0
    movsd %xmm0, %xmm5      # mass_s = rho_s
    mulsd %xmm14, %xmm5     # c2 * mass_s
    addsd %xmm5, %xmm15     # combined mass
    
    # px = c1 * px_s0 + c2 * px_s
    movsd %xmm9, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6      # rho_s * vx_s
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 16(%rsp)   # save combined px
    
    # py = c1 * py_s0 + c2 * py_s
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm2, %xmm6
    movsd %xmm0, %xmm4      # reload rho_s for use
    mulsd %xmm4, %xmm6      # rho_s * vy_s
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 24(%rsp)   # save combined py
    
    # pz = c1 * pz_s0 + c2 * pz_s
    movsd %xmm12, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6      # rho_s * vz_s
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 32(%rsp)   # save combined pz
    
    # energy = c1 * energy_s0 + c2 * energy_s
    movsd 32(%rdx,%r9,8), %xmm0    # reload E_s
    movsd %xmm13, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm4, %xmm6      # rho_s (reload)
    mulsd %xmm0, %xmm6      # rho_s * E_s
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 40(%rsp)   # save combined energy
    
    # Load flux left face [5*i, 5*i+4]
    movsd (%rcx,%r10,8), %xmm0
    movsd 8(%rcx,%r10,8), %xmm1
    movsd 16(%rcx,%r10,8), %xmm2
    movsd 24(%rcx,%r10,8), %xmm3
    movsd 32(%rcx,%r10,8), %xmm4
    
    # Load flux right face [5*(i+1), 5*(i+1)+4]
    lea (%r10), %r11
    add $5, %r11
    movsd (%rcx,%r11,8), %xmm5
    movsd 8(%rcx,%r11,8), %xmm6
    movsd 16(%rcx,%r11,8), %xmm8
    movsd 24(%rcx,%r11,8), %xmm9
    movsd 32(%rcx,%r11,8), %xmm10
    
    # Compute c3*dt/dx and apply flux corrections
    movsd -8(%rbp), %xmm11  # c3
    mulsd %xmm7, %xmm11     # c3*dt/dx
    
    # mass -= c3*dt/dx*(flux_r[0] - flux_l[0])
    subsd %xmm0, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm15, %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm0, 48(%rsp)   # save corrected mass
    
    # px -= c3*dt/dx*(flux_r[1] - flux_l[1])
    subsd %xmm1, %xmm6
    mulsd %xmm11, %xmm6
    movsd 16(%rsp), %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, 56(%rsp)   # save corrected px
    
    # py -= c3*dt/dx*(flux_r[2] - flux_l[2])
    subsd %xmm2, %xmm8
    mulsd %xmm11, %xmm8
    movsd 24(%rsp), %xmm0
    subsd %xmm8, %xmm0
    movsd %xmm0, 16(%rsp)   # reuse stack for corrected py
    
    # pz -= c3*dt/dx*(flux_r[3] - flux_l[3])
    subsd %xmm3, %xmm9
    mulsd %xmm11, %xmm9
    movsd 32(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, 24(%rsp)   # reuse stack for corrected pz
    
    # energy -= c3*dt/dx*(flux_r[4] - flux_l[4])
    subsd %xmm4, %xmm10
    mulsd %xmm11, %xmm10
    movsd 40(%rsp), %xmm0
    subsd %xmm10, %xmm0
    movsd %xmm0, 32(%rsp)   # reuse stack for corrected energy
    
    # Convert back to primitives
    # new_rho = max(mass, smalldens)
    movsd 48(%rsp), %xmm0
    movsd (%rsp), %xmm1     # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm14     # save new_rho in xmm14
    
    # new_vx = px / new_rho
    movsd 56(%rsp), %xmm1
    divsd %xmm14, %xmm1
    movsd %xmm1, %xmm15     # save new_vx in xmm15
    
    # new_vy = py / new_rho
    movsd 16(%rsp), %xmm2
    divsd %xmm14, %xmm2
    movsd %xmm2, %xmm12     # save new_vy in xmm12
    
    # new_vz = pz / new_rho
    movsd 24(%rsp), %xmm3
    divsd %xmm14, %xmm3
    movsd %xmm3, %xmm13     # save new_vz in xmm13
    
    # new_E = max(energy / new_rho, smalle)
    movsd 32(%rsp), %xmm4
    divsd %xmm14, %xmm4
    movsd 8(%rsp), %xmm5    # smalle
    maxsd %xmm5, %xmm4
    movsd %xmm4, %xmm11     # save new_E in xmm11
    
    # new_Ei = max(new_E - 0.5*v_mag_sq, smalle)
    movsd %xmm15, %xmm6
    mulsd %xmm6, %xmm6      # vx^2
    movsd %xmm12, %xmm7
    mulsd %xmm7, %xmm7      # vy^2
    addsd %xmm7, %xmm6
    movsd %xmm13, %xmm7
    mulsd %xmm7, %xmm7      # vz^2
    addsd %xmm7, %xmm6      # v_mag_sq
    
    mov $1, %eax
    cvtsi2sd %eax, %xmm7    # 1.0
    mov $2, %eax
    cvtsi2sd %eax, %xmm8    # 2.0
    divsd %xmm8, %xmm7      # 0.5
    
    mulsd %xmm7, %xmm6      # 0.5 * v_mag_sq
    movsd %xmm11, %xmm7
    subsd %xmm6, %xmm7      # new_E - 0.5*v_mag_sq
    movsd 8(%rsp), %xmm6    # smalle
    maxsd %xmm6, %xmm7
    movsd %xmm7, %xmm10     # save new_Ei in xmm10
    
    # Store back to s
    movsd %xmm14, (%rdx,%r9,8)      # s[6*i+0] = new_rho
    movsd %xmm15, 8(%rdx,%r9,8)     # s[6*i+1] = new_vx
    movsd %xmm12, 16(%rdx,%r9,8)    # s[6*i+2] = new_vy
    movsd %xmm13, 24(%rdx,%r9,8)    # s[6*i+3] = new_vz
    movsd %xmm11, 32(%rdx,%r9,8)    # s[6*i+4] = new_E
    movsd %xmm10, 40(%rdx,%r9,8)    # s[6*i+5] = new_Ei
    
    inc %r8
    jmp .Lcell_loop
    
.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
