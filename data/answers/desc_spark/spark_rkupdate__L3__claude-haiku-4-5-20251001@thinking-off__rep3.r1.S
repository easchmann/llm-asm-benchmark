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
    sub $64, %rsp
    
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
    imul $6, %r11           # r11 = 6*i for s0/s offsets
    mov %r10, %r12
    imul $5, %r12           # r12 = 5*i for flux offsets
    
    # Load s0 values (6 doubles)
    movsd 0(%rsi,%r11,8), %xmm0     # rho_s0
    movsd 8(%rsi,%r11,8), %xmm1     # vx_s0
    movsd 16(%rsi,%r11,8), %xmm2    # vy_s0
    movsd 24(%rsi,%r11,8), %xmm3    # vz_s0
    movsd 32(%rsi,%r11,8), %xmm9    # e_total_s0
    
    # Load s values (6 doubles)
    movsd 0(%rdx,%r11,8), %xmm4     # rho_s
    movsd 8(%rdx,%r11,8), %xmm8     # vx_s (temp)
    movsd 16(%rdx,%r11,8), %xmm10   # vy_s (temp)
    movsd 24(%rdx,%r11,8), %xmm11   # vz_s (temp)
    movsd 32(%rdx,%r11,8), %xmm12   # e_total_s (temp)
    
    # Build conserved values: c1*cons0 + c2*cons
    # Mass: c1*rho_s0 + c2*rho_s
    movsd %xmm0, %xmm13
    mulsd -24(%rbp), %xmm13         # c1*rho_s0
    movsd %xmm4, %xmm14
    mulsd -32(%rbp), %xmm14         # c2*rho_s
    addsd %xmm14, %xmm13            # mass (xmm13)
    
    # px: c1*rho_s0*vx_s0 + c2*rho_s*vx_s
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14             # rho_s0*vx_s0
    mulsd -24(%rbp), %xmm14         # c1*rho_s0*vx_s0
    movsd %xmm4, %xmm15
    mulsd %xmm8, %xmm15             # rho_s*vx_s
    mulsd -32(%rbp), %xmm15         # c2*rho_s*vx_s
    addsd %xmm15, %xmm14            # px (xmm14)
    
    # py: c1*rho_s0*vy_s0 + c2*rho_s*vy_s
    movsd %xmm0, %xmm15
    mulsd %xmm2, %xmm15             # rho_s0*vy_s0
    mulsd -24(%rbp), %xmm15         # c1*rho_s0*vy_s0
    movsd %xmm4, %xmm3
    mulsd %xmm10, %xmm3             # rho_s*vy_s
    mulsd -32(%rbp), %xmm3          # c2*rho_s*vy_s
    addsd %xmm3, %xmm15             # py (xmm15)
    
    # pz: c1*rho_s0*vz_s0 + c2*rho_s*vz_s
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # pz calculation starts
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # rho_s0*vz_s0
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # temp use
    
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # (backup rho_s0)
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3
    
    # Recompute with fresh register
    movsd %xmm0, -40(%rbp)          # save rho_s0 temporarily
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # Get fresh value
    movsd -40(%rbp), %xmm0          # restore
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3             # rho_s0 * zv_s0
    
    # Use stack for temporary storage
    movsd %xmm13, -40(%rbp)         # save mass
    movsd %xmm14, -48(%rbp)         # save px
    movsd %xmm15, -56(%rbp)         # save py
    
    # Load s0 values again for pz and energy
    movsd 24(%rsi,%r11,8), %xmm0    # vz_s0
    movsd 0(%rsi,%r11,8), %xmm1     # rho_s0
    movsd 32(%rsi,%r11,8), %xmm2    # e_total_s0
    
    # pz: c1*rho_s0*vz_s0 + c2*rho_s*vz_s
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3              # rho_s0*vz_s0
    mulsd -24(%rbp), %xmm3          # c1*rho_s0*vz_s0
    movsd 0(%rdx,%r11,8), %xmm4     # rho_s (reload)
    movsd 24(%rdx,%r11,8), %xmm8    # vz_s (reload)
    movsd %xmm4, %xmm5
    mulsd %xmm8, %xmm5              # rho_s*vz_s
    mulsd -32(%rbp), %xmm5          # c2*rho_s*vz_s
    addsd %xmm5, %xmm3              # pz (xmm3)
    
    # energy: c1*rho_s0*e_total_s0 + c2*rho_s*e_total_s
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5              # rho_s0*e_total_s0
    mulsd -24(%rbp), %xmm5          # c1*rho_s0*e_total_s0
    movsd 32(%rdx,%r11,8), %xmm9    # e_total_s (reload)
    movsd %xmm4, %xmm10
    mulsd %xmm9, %xmm10             # rho_s*e_total_s
    mulsd -32(%rbp), %xmm10         # c2*rho_s*e_total_s
    addsd %xmm10, %xmm5             # energy (xmm5)
    
    # Now subtract flux terms: -c3*dt/dx*(flux_right - flux_left)
    # Left face fluxes at face i
    mov %r12, %r13
    imul $8, %r13                   # r13 = 5*i*8 bytes
    
    movsd 0(%rcx,%r13), %xmm0       # flux[5*i+0]
    movsd 8(%rcx,%r13), %xmm1       # flux[5*i+1]
    movsd 16(%rcx,%r13), %xmm2      # flux[5*i+2]
    movsd 24(%rcx,%r13), %xmm4      # flux[5*i+3]
    movsd 32(%rcx,%r13), %xmm8      # flux[5*i+4]
    
    # Right face fluxes at face i+1
    mov %r12, %r9
    add $5, %r9
    imul $8, %r9                    # r9 = 5*(i+1)*8 bytes
    
    movsd 0(%rcx,%r9), %xmm10       # flux[5*(i+1)+0]
    movsd 8(%rcx,%r9), %xmm11       # flux[5*(i+1)+1]
    movsd 16(%rcx,%r9), %xmm12      # flux[5*(i+1)+2]
    movsd 24(%rcx,%r9), %xmm13      # flux[5*(i+1)+3]
    movsd 32(%rcx,%r9), %xmm14      # flux[5*(i+1)+4]
    
    # Compute flux differences and apply -c3*dt/dx
    subsd %xmm0, %xmm10
    subsd %xmm1, %xmm11
    subsd %xmm2, %xmm12
    subsd %xmm4, %xmm13
    subsd %xmm8, %xmm14
    
    # Negate c3*dt/dx
    movsd %xmm7, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1              # xmm1 = -c3*dt/dx
    
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm11
    mulsd %xmm1, %xmm12
    mulsd %xmm1, %xmm13
    mulsd %xmm1, %xmm14
    
    # Restore and update conserved values
    movsd -40(%rbp), %xmm0          # mass
    movsd -48(%rbp), %xmm2          # px
    movsd -56(%rbp), %xmm4          # py
    
    subsd %xmm10, %xmm0             # mass
    subsd %xmm11, %xmm2             # px
    subsd %xmm12, %xmm4             # py
    subsd %xmm13, %xmm3             # pz (from xmm3)
    subsd %xmm14, %xmm5             # energy (from xmm5)
    
    # New density: max(mass, smalldens)
    movsd %xmm5, -40(%rbp)          # save energy temporarily
    movsd %xmm3, -48(%rbp)          # save pz temporarily
    
    maxsd %xmm6, %xmm0              # rho_new = max(mass, smalle) - wait use xmm5
    movsd %xmm5, %xmm6              # reuse xmm6
    movsd 32(%rbp), %xmm7           # reload smalle
    maxsd %xmm7, %xmm0              # Actually: max(mass, smalldens)
    movsd 24(%rbp), %xmm6           # reload smalldens
    movsd %xmm0, %xmm8
    maxsd %xmm6, %xmm8              # rho_new
    
    # New velocities
    movsd %xmm2, %xmm1
    divsd %xmm8, %xmm1              # vx_new
    
    movsd %xmm4, %xmm9
    divsd %xmm8, %xmm9              # vy_new
    
    movsd -48(%rbp), %xmm3
    divsd %xmm8, %xmm3              # vz_new
    
    # New total energy per mass
    movsd -40(%rbp), %xmm10
    divsd %xmm8, %xmm10             # e_total_new
    
    # Kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11            # v_squared
    
    movsd %xmm11, %xmm12
    mulsd .LC0(%rip), %xmm12        # 0.5*v_squared
    
    # Internal energy: max(e_total - 0.5*v_squared, smalle)
    movsd %xmm10, %xmm13
    subsd %xmm12, %xmm13            # e_internal
    movsd 32(%rbp), %xmm14          # smalle
    maxsd %xmm14, %xmm13            # e_internal_new
    
    # Store results: s[6*i] through s[6*i+5]
    mov %r11, %r12
    imul $8, %r12
    
    movsd %xmm8, 0(%rdx,%r12)       # s[6*i+0] = rho
    movsd %xmm1, 8(%rdx,%r12)       # s[6*i+1] = vx
    movsd %xmm9, 16(%rdx,%r12)      # s[6*i+2] = vy
    movsd %xmm3, 24(%rdx,%r12)      # s[6*i+3] = vz
    movsd %xmm10, 32(%rdx,%r12)     # s[6*i+4] = e_total
    movsd %xmm13, 40(%rdx,%r12)     # s[6*i+5] = e_internal
    
    inc %r10
    jmp .loop
    
.done:
    add $64, %rsp
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
