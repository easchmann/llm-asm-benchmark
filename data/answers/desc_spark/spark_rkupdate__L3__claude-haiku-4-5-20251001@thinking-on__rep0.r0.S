.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    # Save parameters to stack
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
    movsd %xmm0, -8(%rbp)     # dt
    movsd %xmm1, -16(%rbp)    # dx
    movsd %xmm2, -24(%rbp)    # c1
    movsd %xmm3, -32(%rbp)    # c2
    movsd %xmm4, -40(%rbp)    # c3
    movsd %xmm5, -48(%rbp)    # smalldens
    movsd %xmm6, -56(%rbp)    # smalle
    mov %rcx, -64(%rbp)       # flux pointer
    
    # Precompute c3*dt/dx
    movsd -8(%rbp), %xmm0     # dt
    divsd -16(%rbp), %xmm0    # dt/dx
    mulsd -40(%rbp), %xmm0    # (dt/dx)*c3
    movsd %xmm0, -72(%rbp)    # save c3*dt/dx
    
    xor %r14, %r14            # i = 0
    
.Lcell_loop:
    cmp %rdi, %r14
    jge .Lcell_done
    
    # Calculate element offsets
    mov %r14, %r15
    imul $6, %r15             # r15 = 6*i (for s0/s)
    mov %r14, %r13
    imul $5, %r13             # r13 = 5*i (for flux left face)
    
    # Load s0[6*i..6*i+4]: density, vx, vy, vz, E
    movsd (%rsi,%r15,8), %xmm0
    movsd 8(%rsi,%r15,8), %xmm1
    movsd 16(%rsi,%r15,8), %xmm2
    movsd 24(%rsi,%r15,8), %xmm3
    movsd 32(%rsi,%r15,8), %xmm4
    
    # Convert to conserved: rho, rho*vx, rho*vy, rho*vz, rho*E
    movsd %xmm0, -80(%rbp)    # rho0
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -88(%rbp)    # rho0*vx0
    movsd (%rsi,%r15,8), %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -96(%rbp)    # rho0*vy0
    movsd (%rsi,%r15,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -104(%rbp)   # rho0*vz0
    movsd (%rsi,%r15,8), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, -112(%rbp)   # rho0*E0
    
    # Load s[6*i..6*i+4]: density, vx, vy, vz, E
    movsd (%rdx,%r15,8), %xmm0
    movsd 8(%rdx,%r15,8), %xmm1
    movsd 16(%rdx,%r15,8), %xmm2
    movsd 24(%rdx,%r15,8), %xmm3
    movsd 32(%rdx,%r15,8), %xmm4
    
    # Convert to conserved
    movsd %xmm0, -120(%rbp)   # rho_s
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -128(%rbp)   # rho_s*vx_s
    movsd (%rdx,%r15,8), %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -136(%rbp)   # rho_s*vy_s
    movsd (%rdx,%r15,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -144(%rbp)   # rho_s*vz_s
    movsd (%rdx,%r15,8), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, -152(%rbp)   # rho_s*E_s
    
    # Load left face fluxes flux[5*i..5*i+4]
    mov -64(%rbp), %rcx
    movsd (%rcx,%r13,8), %xmm0
    movsd 8(%rcx,%r13,8), %xmm1
    movsd 16(%rcx,%r13,8), %xmm2
    movsd 24(%rcx,%r13,8), %xmm3
    movsd 32(%rcx,%r13,8), %xmm4
    movsd %xmm0, -160(%rbp)
    movsd %xmm1, -168(%rbp)
    movsd %xmm2, -176(%rbp)
    movsd %xmm3, -184(%rbp)
    movsd %xmm4, -192(%rbp)
    
    # Load right face fluxes flux[5*(i+1)..5*(i+1)+4]
    mov %r13, %r12
    add $5, %r12
    movsd (%rcx,%r12,8), %xmm0
    movsd 8(%rcx,%r12,8), %xmm1
    movsd 16(%rcx,%r12,8), %xmm2
    movsd 24(%rcx,%r12,8), %xmm3
    movsd 32(%rcx,%r12,8), %xmm4
    movsd %xmm0, -200(%rbp)
    movsd %xmm1, -208(%rbp)
    movsd %xmm2, -216(%rbp)
    movsd %xmm3, -224(%rbp)
    movsd %xmm4, -232(%rbp)
    
    # Update rho_new = c1*rho0 + c2*rho_s - (c3*dt/dx)*(flux_r[0] - flux_l[0])
    movsd -80(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1
    subsd -160(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)
    
    # Update momentum x: c1*(rho0*vx0) + c2*(rhos*vxs) - (c3*dt/dx)*(flux_r[1] - flux_l[1])
    movsd -88(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    subsd -168(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)
    
    # Update momentum y
    movsd -96(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    subsd -176(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    # Update momentum z
    movsd -104(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -224(%rbp), %xmm1
    subsd -184(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)
    
    # Update energy
    movsd -112(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    subsd -192(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    # Convert back to primitive: divide by density
    movsd -240(%rbp), %xmm7
    
    # vx = px_new / rho_new
    movsd -248(%rbp), %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, -248(%rbp)
    
    # vy = py_new / rho_new
    movsd -256(%rbp), %xmm1
    divsd %xmm7, %xmm1
    movsd %xmm1, -256(%rbp)
    
    # vz = pz_new / rho_new
    movsd -264(%rbp), %xmm2
    divsd %xmm7, %xmm2
    movsd %xmm2, -264(%rbp)
    
    # E_new = pe_new / rho_new, clamped to smalle
    movsd -272(%rbp), %xmm3
    divsd %xmm7, %xmm3
    movsd -56(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, -272(%rbp)
    
    # e_new = E_new - 0.5*(vx^2 + vy^2 + vz^2), clamped to smalle
    movsd -248(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd .Lhalf(%rip), %xmm4
    mulsd %xmm4, %xmm0
    movsd -272(%rbp), %xmm3
    subsd %xmm0, %xmm3
    movsd -56(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, -280(%rbp)
    
    # Store results s[6*i..6*i+5]
    lea (%rdx,%r15,8), %r10
    movsd -240(%rbp), %xmm0
    movsd %xmm0, (%r10)
    movsd -248(%rbp), %xmm1
    movsd %xmm1, 8(%r10)
    movsd -256(%rbp), %xmm2
    movsd %xmm2, 16(%r10)
    movsd -264(%rbp), %xmm3
    movsd %xmm3, 24(%r10)
    movsd -272(%rbp), %xmm4
    movsd %xmm4, 32(%r10)
    movsd -280(%rbp), %xmm5
    movsd %xmm5, 40(%r10)
    
    inc %r14
    jmp .Lcell_loop
    
.Lcell_done:
    mov %rbp, %rsp
    pop %rbp
    ret

.Lhalf:
    .double 0.5
