.globl spark_rkupdate

spark_rkupdate:
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # [rsp+8] = c3
    # [rsp+16] = smalldens
    # [rsp+24] = smalle
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    # Save parameters on stack for later access
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    
    # Load remaining parameters from stack
    movsd 16(%rbp), %xmm4   # c3
    movsd 24(%rbp), %xmm5   # smalldens
    movsd 32(%rbp), %xmm6   # smalle
    
    # Precompute -c3 * dt/dx
    movsd -8(%rbp), %xmm7   # dt
    movsd -16(%rbp), %xmm8  # dx
    divsd %xmm8, %xmm7      # xmm7 = dt/dx
    mulsd %xmm4, %xmm7      # xmm7 = c3*dt/dx
    
    xor %r10, %r10          # i = 0
    
.loop:
    cmp %rdi, %r10
    jge .done
    
    # Calculate array indices
    mov %r10, %r11
    imul $6, %r11           # r11 = 6*i for s0/s
    mov %r10, %r12
    imul $5, %r12           # r12 = 5*i for flux
    
    # Load s0 values
    movsd 0(%rsi,%r11,8), %xmm10    # rho_s0
    movsd 8(%rsi,%r11,8), %xmm11    # vx_s0
    movsd 16(%rsi,%r11,8), %xmm12   # vy_s0
    movsd 24(%rsi,%r11,8), %xmm13   # vz_s0
    movsd 32(%rsi,%r11,8), %xmm14   # e_total_s0
    
    # Load s values
    movsd 0(%rdx,%r11,8), %xmm15    # rho_s
    movsd 8(%rdx,%r11,8), %xmm0     # vx_s
    movsd 16(%rdx,%r11,8), %xmm1    # vy_s
    movsd 24(%rdx,%r11,8), %xmm2    # vz_s
    movsd 32(%rdx,%r11,8), %xmm3    # e_total_s
    
    # Build conserved values from s0: c1*cons0
    movsd %xmm10, %xmm20
    mulsd -24(%rbp), %xmm20         # c1*rho
    
    movsd %xmm10, %xmm21
    mulsd %xmm11, %xmm21            # rho*vx
    mulsd -24(%rbp), %xmm21         # c1*rho*vx
    
    movsd %xmm10, %xmm22
    mulsd %xmm12, %xmm22            # rho*vy
    mulsd -24(%rbp), %xmm22         # c1*rho*vy
    
    movsd %xmm10, %xmm23
    mulsd %xmm13, %xmm23            # rho*vz
    mulsd -24(%rbp), %xmm23         # c1*rho*vz
    
    movsd %xmm10, %xmm24
    mulsd %xmm14, %xmm24            # rho*e
    mulsd -24(%rbp), %xmm24         # c1*rho*e
    
    # Add c2*cons from s
    movsd %xmm15, %xmm8
    mulsd -32(%rbp), %xmm8          # c2*rho
    addsd %xmm8, %xmm20
    
    movsd %xmm15, %xmm8
    mulsd %xmm0, %xmm8              # rho*vx
    mulsd -32(%rbp), %xmm8          # c2*rho*vx
    addsd %xmm8, %xmm21
    
    movsd %xmm15, %xmm8
    mulsd %xmm1, %xmm8              # rho*vy
    mulsd -32(%rbp), %xmm8          # c2*rho*vy
    addsd %xmm8, %xmm22
    
    movsd %xmm15, %xmm8
    mulsd %xmm2, %xmm8              # rho*vz
    mulsd -32(%rbp), %xmm8          # c2*rho*vz
    addsd %xmm8, %xmm23
    
    movsd %xmm15, %xmm8
    mulsd %xmm3, %xmm8              # rho*e
    mulsd -32(%rbp), %xmm8          # c2*rho*e
    addsd %xmm8, %xmm24
    
    # Subtract flux terms: -c3*dt/dx*(flux_right - flux_left)
    mov %r12, %r13
    imul $5, %r13
    
    # Load left face fluxes
    movsd 0(%rcx,%r13,8), %xmm8     # flux[5*i+0]
    movsd 8(%rcx,%r13,8), %xmm9     # flux[5*i+1]
    movsd 16(%rcx,%r13,8), %xmm10   # flux[5*i+2]
    movsd 24(%rcx,%r13,8), %xmm11   # flux[5*i+3]
    movsd 32(%rcx,%r13,8), %xmm12   # flux[5*i+4]
    
    # Load right face fluxes at i+1
    mov %r12, %r13
    add $5, %r13
    imul $8, %r13
    
    movsd 0(%rcx,%r13), %xmm13      # flux[5*(i+1)+0]
    movsd 8(%rcx,%r13), %xmm14      # flux[5*(i+1)+1]
    movsd 16(%rcx,%r13), %xmm15     # flux[5*(i+1)+2]
    movsd 24(%rcx,%r13), %xmm0      # flux[5*(i+1)+3]
    movsd 32(%rcx,%r13), %xmm1      # flux[5*(i+1)+4]
    
    # Compute flux differences
    subsd %xmm8, %xmm13
    subsd %xmm9, %xmm14
    subsd %xmm10, %xmm15
    subsd %xmm11, %xmm0
    subsd %xmm12, %xmm1
    
    # Multiply by -c3*dt/dx and subtract
    xorpd %xmm2, %xmm2
    movsd %xmm7, %xmm3
    xorpd %xmm3, %xmm2
    subsd %xmm7, %xmm2             # xmm2 = -c3*dt/dx
    
    mulsd %xmm2, %xmm13
    subsd %xmm13, %xmm20           # Update mass
    
    mulsd %xmm2, %xmm14
    subsd %xmm14, %xmm21           # Update px
    
    mulsd %xmm2, %xmm15
    subsd %xmm15, %xmm22           # Update py
    
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm23            # Update pz
    
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm24            # Update e
    
    # New density
    movsd %xmm20, %xmm10
    maxsd %xmm5, %xmm10             # max(mass, smalldens)
    
    # New velocities
    movsd %xmm21, %xmm11
    divsd %xmm10, %xmm11            # vx_new
    
    movsd %xmm22, %xmm12
    divsd %xmm10, %xmm12            # vy_new
    
    movsd %xmm23, %xmm13
    divsd %xmm10, %xmm13            # vz_new
    
    # New total energy per mass
    movsd %xmm24, %xmm14
    divsd %xmm10, %xmm14            # e_total_new
    
    # Kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd %xmm11, %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm13, %xmm0
    mulsd %xmm13, %xmm0
    addsd %xmm0, %xmm15             # v_squared
    
    movsd $0.5, %xmm0
    mulsd %xmm15, %xmm0             # 0.5*v_squared
    
    # Internal energy
    movsd %xmm14, %xmm1
    subsd %xmm0, %xmm1              # e_internal
    maxsd %xmm6, %xmm1              # max(e_internal, smalle)
    
    # Store results: s[6*i] through s[6*i+5]
    mov %r11, %r12
    imul $8, %r12
    
    movsd %xmm10, 0(%rdx,%r12)      # s[6*i+0] = rho
    movsd %xmm11, 8(%rdx,%r12)      # s[6*i+1] = vx
    movsd %xmm12, 16(%rdx,%r12)     # s[6*i+2] = vy
    movsd %xmm13, 24(%rdx,%r12)     # s[6*i+3] = vz
    movsd %xmm14, 32(%rdx,%r12)     # s[6*i+4] = e_total
    movsd %xmm1, 40(%rdx,%r12)      # s[6*i+5] = e_internal
    
    inc %r10
    jmp .loop
    
.done:
    add $32, %rsp
    pop %rbp
    ret
