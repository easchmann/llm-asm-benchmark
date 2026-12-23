.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    
    # Save floating point parameters
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute c3 * dt / dx
    movsd %xmm4, %xmm7
    mulsd -8(%rbp), %xmm7
    divsd -16(%rbp), %xmm7
    movsd %xmm7, -64(%rbp)
    
    xor %r8, %r8            # i = 0
    
.cell_loop:
    cmp %rdi, %r8
    jge .exit
    
    # Compute byte offsets
    mov %r8, %rax
    imul $48, %rax          # 6 * 8 bytes per cell
    
    mov %r8, %r9
    imul $40, %r9           # 5 * 8 bytes for flux indexing
    
    # Load s0 values
    movsd (%rsi, %rax), %xmm0   # rho0
    movsd 8(%rsi, %rax), %xmm1  # vx0
    movsd 16(%rsi, %rax), %xmm2 # vy0
    movsd 24(%rsi, %rax), %xmm3 # vz0
    movsd 32(%rsi, %rax), %xmm4 # e_total0
    
    # Compute conserved from s0 and store on local stack
    movsd %xmm0, -72(%rbp)      # cons_rho0
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -80(%rbp)      # cons_px0 = rho0 * vx0
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, (%rsp)         # cons_py0 = rho0 * vy0
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 8(%rsp)        # cons_pz0 = rho0 * vz0
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 16(%rsp)       # cons_e0 = rho0 * e_total0
    
    # Load s values
    movsd (%rdx, %rax), %xmm0   # rho_s
    movsd 8(%rdx, %rax), %xmm1  # vx_s
    movsd 16(%rdx, %rax), %xmm2 # vy_s
    movsd 24(%rdx, %rax), %xmm3 # vz_s
    movsd 32(%rdx, %rax), %xmm4 # e_total_s
    
    # Compute conserved from s
    # cons_rho_s = rho_s
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 24(%rsp)       # cons_px_s = rho_s * vx_s
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 32(%rsp)       # cons_py_s = rho_s * vy_s
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 40(%rsp)       # cons_pz_s = rho_s * vz_s
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, 48(%rsp)       # cons_e_s = rho_s * e_total_s
    movsd %xmm0, 56(%rsp)       # cons_rho_s = rho_s
    
    # Load flux values
    movsd (%rcx, %r9), %xmm5        # flux_left[0]
    movsd 40(%rcx, %r9), %xmm6      # flux_right[0]
    subsd %xmm5, %xmm6              # xmm6 = flux_right[0] - flux_left[0]
    mulsd -64(%rbp), %xmm6          # multiply by c3*dt/dx
    
    # Update mass: c1*cons_rho0 + c2*cons_rho_s - c3*dt/dx*(F_right - F_left)
    movsd -72(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0          # c1 * cons_rho0
    movsd 56(%rsp), %xmm7
    mulsd -32(%rbp), %xmm7          # c2 * cons_rho_s
    addsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    maxsd -48(%rbp), %xmm0          # max with smalldens
    movsd %xmm0, 64(%rsp)           # store new_rho_conserved
    
    # Update px
    movsd 8(%rcx, %r9), %xmm5
    movsd 48(%rcx, %r9), %xmm6
    subsd %xmm5, %xmm6
    mulsd -64(%rbp), %xmm6
    movsd -80(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd 24(%rsp), %xmm7
    mulsd -32(%rbp), %xmm7
    addsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, 72(%rsp)
    
    # Update py
    movsd 16(%rcx, %r9), %xmm5
    movsd 56(%rcx, %r9), %xmm6
    subsd %xmm5, %xmm6
    mulsd -64(%rbp), %xmm6
    movsd (%rsp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd 32(%rsp), %xmm7
    mulsd -32(%rbp), %xmm7
    addsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    sub $48, %rsp
    movsd %xmm0, (%rsp)
    
    # Update pz
    movsd 24(%rcx, %r9), %xmm5
    movsd 64(%rcx, %r9), %xmm6
    subsd %xmm5, %xmm6
    mulsd -64(%rbp), %xmm6
    movsd 56(%rsp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd 88(%rsp), %xmm7
    mulsd -32(%rbp), %xmm7
    addsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, 8(%rsp)
    
    # Update energy
    movsd 32(%rcx, %r9), %xmm5
    movsd 72(%rcx, %r9), %xmm6
    subsd %xmm5, %xmm6
    mulsd -64(%rbp), %xmm6
    movsd 64(%rsp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd 96(%rsp), %xmm7
    mulsd -32(%rbp), %xmm7
    addsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, 16(%rsp)
    
    add $48, %rsp
    
    # Load conserved results
    movsd 64(%rsp), %xmm0   # new_rho
    movsd 72(%rsp), %xmm1   # new_px
    movsd (%rsp), %xmm2     # new_py
    movsd 8(%rsp), %xmm3    # new_pz
    movsd 16(%rsp), %xmm4   # new_e
    
    # Convert to primitive
    movsd %xmm0, %xmm5      # new_rho
    
    # Velocities
    movsd %xmm1, %xmm6
    divsd %xmm5, %xmm6      # vx = px / rho
    movsd %xmm6, %xmm1
    
    movsd %xmm2, %xmm6
    divsd %xmm5, %xmm6      # vy = py / rho
    movsd %xmm6, %xmm2
    
    movsd %xmm3, %xmm6
    divsd %xmm5, %xmm6      # vz = pz / rho
    movsd %xmm6, %xmm3
    
    # Total energy per mass
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6      # e_total = e / rho
    maxsd -56(%rbp), %xmm6  # max with smalle
    movsd %xmm6, %xmm4
    
    # Kinetic energy
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    mov $2, %r10d
    cvtsi2sd %r10d, %xmm6
    divsd %xmm6, %xmm7
    
    # Internal energy
    movsd %xmm4, %xmm6
    subsd %xmm7, %xmm6
    maxsd -56(%rbp), %xmm6
    
    # Store results back to s[6*i:6*i+6]
    mov %r8, %rax
    imul $48, %rax
    movsd %xmm0, (%rdx, %rax)
    movsd %xmm1, 8(%rdx, %rax)
    movsd %xmm2, 16(%rdx, %rax)
    movsd %xmm3, 24(%rdx, %rax)
    movsd %xmm4, 32(%rdx, %rax)
    movsd %xmm6, 40(%rdx, %rax)
    
    inc %r8
    jmp .cell_loop
    
.exit:
    leave
    ret
