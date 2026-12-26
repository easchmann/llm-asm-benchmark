.section .text
.globl spark_rkupdate

spark_rkupdate:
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
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    # Store parameters
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    movsd %xmm4, -40(%rbp)   # c3
    movsd %xmm5, -48(%rbp)   # smalldens
    movsd %xmm6, -56(%rbp)   # smalle
    
    # Compute dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    xor %r8, %r8             # i = 0
    
.Lcell_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    # Compute offsets
    mov %r8, %r9
    imul $6, %r9
    mov %r8, %r10
    imul $5, %r10
    
    # Load s0[6*i+0:5]
    movsd (%rsi,%r9,8), %xmm0      # rho_s0
    movsd 8(%rsi,%r9,8), %xmm1     # vx_s0
    movsd 16(%rsi,%r9,8), %xmm2    # vy_s0
    movsd 24(%rsi,%r9,8), %xmm3    # vz_s0
    movsd 32(%rsi,%r9,8), %xmm4    # E_s0
    
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -80(%rbp)
    movsd %xmm2, -88(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -104(%rbp)
    
    # Load s[6*i+0:4]
    movsd (%rdx,%r9,8), %xmm0      # rho_s
    movsd 8(%rdx,%r9,8), %xmm1     # vx_s
    movsd 16(%rdx,%r9,8), %xmm2    # vy_s
    movsd 24(%rdx,%r9,8), %xmm3    # vz_s
    movsd 32(%rdx,%r9,8), %xmm4    # E_s
    
    movsd %xmm0, -112(%rbp)
    movsd %xmm1, -120(%rbp)
    movsd %xmm2, -128(%rbp)
    movsd %xmm3, -136(%rbp)
    movsd %xmm4, -144(%rbp)
    
    # Load flux[5*i:5]
    movsd (%rcx,%r10,8), %xmm0     # flux_left[0]
    movsd 8(%rcx,%r10,8), %xmm1    # flux_left[1]
    movsd 16(%rcx,%r10,8), %xmm2   # flux_left[2]
    movsd 24(%rcx,%r10,8), %xmm3   # flux_left[3]
    movsd 32(%rcx,%r10,8), %xmm4   # flux_left[4]
    
    movsd %xmm0, -152(%rbp)
    movsd %xmm1, -160(%rbp)
    movsd %xmm2, -168(%rbp)
    movsd %xmm3, -176(%rbp)
    movsd %xmm4, -184(%rbp)
    
    # Load flux[5*(i+1):5*(i+1)+5]
    mov %r10, %r11
    add $5, %r11
    movsd (%rcx,%r11,8), %xmm0     # flux_right[0]
    movsd 8(%rcx,%r11,8), %xmm1    # flux_right[1]
    movsd 16(%rcx,%r11,8), %xmm2   # flux_right[2]
    movsd 24(%rcx,%r11,8), %xmm3   # flux_right[3]
    movsd 32(%rcx,%r11,8), %xmm4   # flux_right[4]
    
    movsd %xmm0, -192(%rbp)
    movsd %xmm1, -200(%rbp)
    movsd %xmm2, -208(%rbp)
    movsd %xmm3, -216(%rbp)
    movsd %xmm4, -224(%rbp)
    
    # Compute c3*dt/dx
    movsd -40(%rbp), %xmm0  # c3
    movsd -64(%rbp), %xmm1  # dt/dx
    mulsd %xmm1, %xmm0      # c3*dt/dx
    movsd %xmm0, -232(%rbp)
    
    # Compute new mass: c1*rho_s0 + c2*rho_s - c3*dt/dx*(flux_r[0] - flux_l[0])
    movsd -24(%rbp), %xmm0  # c1
    movsd -72(%rbp), %xmm1  # rho_s0
    mulsd %xmm0, %xmm1
    
    movsd -32(%rbp), %xmm0  # c2
    movsd -112(%rbp), %xmm2 # rho_s
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    
    movsd -192(%rbp), %xmm0 # flux_right[0]
    movsd -152(%rbp), %xmm1 # flux_left[0]
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, -240(%rbp) # new_mass
    
    # Compute px, py, pz, energy similarly
    # new_px = c1*(rho_s0*vx_s0) + c2*(rho_s*vx_s) - c3*dt/dx*(flux_r[1]-flux_l[1])
    movsd -24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -120(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -200(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, -248(%rbp)
    
    # new_py
    movsd -24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -128(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -208(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, -256(%rbp)
    
    # new_pz
    movsd -24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -136(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -216(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, -264(%rbp)
    
    # new_energy
    movsd -24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -144(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -224(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, -272(%rbp)
    
    # Convert to primitives
    # new_rho = max(new_mass, smalldens)
    movsd -240(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    # new_vx = new_px / new_rho
    movsd -248(%rbp), %xmm0
    divsd %xmm0, -280(%rbp)
    
    movsd -248(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
    # new_vy = new_py / new_rho
    movsd -256(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)
    
    # new_vz = new_pz / new_rho
    movsd -264(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)
    
    # new_E = max(new_energy / new_rho, smalle)
    movsd -272(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)
    
    # new_Ei = max(new_E - 0.5*v^2, smalle)
    movsd -288(%rbp), %xmm0
    movsd -296(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    mulsd %xmm0, %xmm0
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0      # v_mag_sq
    
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0      # 0.5 * v_mag_sq
    
    movsd -312(%rbp), %xmm1
    subsd %xmm0, %xmm1      # new_E - 0.5*v^2
    
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -320(%rbp)
    
    # Store back to s
    movsd -280(%rbp), %xmm0
    movsd %xmm0, (%rdx,%r9,8)
    
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 8(%rdx,%r9,8)
    
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 16(%rdx,%r9,8)
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 24(%rdx,%r9,8)
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 32(%rdx,%r9,8)
    
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 40(%rdx,%r9,8)
    
    inc %r8
    jmp .Lcell_loop
    
.Ldone:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
