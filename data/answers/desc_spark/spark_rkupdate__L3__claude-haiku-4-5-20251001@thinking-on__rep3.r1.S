.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    
    sub $120, %rsp
    
    # Save floating point parameters in frame
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute c3 * dt / dx
    movsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7
    divsd %xmm1, %xmm7
    movsd %xmm7, -64(%rbp)
    
    xor %r8, %r8  # i = 0
    
.cell_loop:
    cmp %rdi, %r8
    jge .exit
    
    # Compute byte offsets
    mov %r8, %rax
    imul $48, %rax  # 6 * 8 bytes per cell
    
    mov %r8, %r9
    imul $40, %r9   # 5 * 8 bytes for flux indexing
    
    # Load s0 primitive values (rho0, vx0, vy0, vz0, e_total0)
    movsd (%rsi, %rax), %xmm0
    movsd 8(%rsi, %rax), %xmm1
    movsd 16(%rsi, %rax), %xmm2
    movsd 24(%rsi, %rax), %xmm3
    movsd 32(%rsi, %rax), %xmm4
    
    # Compute conserved from s0
    movsd %xmm0, -72(%rbp)  # cons_rho0
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -80(%rbp)  # cons_px0
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -88(%rbp)  # cons_py0
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -96(%rbp)  # cons_pz0
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -104(%rbp) # cons_e0
    
    # Load s primitive values
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    movsd 16(%rdx, %rax), %xmm2
    movsd 24(%rdx, %rax), %xmm3
    movsd 32(%rdx, %rax), %xmm4
    
    # === Update mass ===
    movsd -72(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd (%rcx, %r9), %xmm6
    movsd 40(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    maxsd -48(%rbp), %xmm5
    movsd %xmm5, -112(%rbp)
    
    # === Update x-momentum ===
    movsd -80(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 8(%rcx, %r9), %xmm6
    movsd 48(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, -120(%rbp)
    
    # === Update y-momentum ===
    movsd -88(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 16(%rcx, %r9), %xmm6
    
    # Need more stack space for y-momentum and beyond
    sub $64, %rsp
    movsd 56(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, (%rsp)
    
    # === Update z-momentum ===
    movsd -96(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd -112(%rbp), %xmm0
    movsd 8(%rsp), %xmm6
    movsd %xmm3, %xmm7
    movsd -120(%rbp), %xmm3
    movsd 16(%rsp), %xmm4
    
    # Reload values
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    movsd 16(%rdx, %rax), %xmm2
    movsd 24(%rdx, %rax), %xmm3_val
    movsd 32(%rdx, %rax), %xmm4_val
    
    # This is getting complicated, let me restart with a simpler approach
    add $64, %rsp
    
    # Simpler: store all conserved in stack-based temp area and recalculate as needed
    # Store new conserved values at temporary locations
    movsd -112(%rbp), %xmm0  # new mass (recalc if needed)
    
    # Convert conserved to primitive
    # new_rho already calculated
    movsd -112(%rbp), %xmm0
    
    # For momentum values, recalculate them now
    # new mass
    movsd -72(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    
    # Reload s values
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    movsd 16(%rdx, %rax), %xmm2
    movsd 24(%rdx, %rax), %xmm3
    movsd 32(%rdx, %rax), %xmm4
    
    movsd %xmm0, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd (%rcx, %r9), %xmm6
    movsd 40(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    maxsd -48(%rbp), %xmm5
    movsd %xmm5, (%rsp)      # rho_new on stack
    
    # new px
    movsd -80(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 8(%rcx, %r9), %xmm6
    movsd 48(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, 8(%rsp)
    
    # new py
    movsd -88(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 16(%rcx, %r9), %xmm6
    movsd 56(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, 16(%rsp)
    
    # new pz
    movsd -96(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rcx, %r9), %xmm6
    movsd 64(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, 24(%rsp)
    
    # new e
    movsd -104(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm4, %xmm7
    mulsd %xmm7, %xmm6
    mulsd -32(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd 32(%rcx, %r9), %xmm6
    movsd 72(%rcx, %r9), %xmm7
    subsd %xmm6, %xmm7
    mulsd -64(%rbp), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, 32(%rsp)
    
    # Convert conserved to primitive
    movsd (%rsp), %xmm0      # new_rho
    movsd 8(%rsp), %xmm1     # new_px
    movsd 16(%rsp), %xmm2    # new_py
    movsd 24(%rsp), %xmm3    # new_pz
    movsd 32(%rsp), %xmm4    # new_e
    
    movsd %xmm0, %xmm5       # Keep density in xmm5
    
    # Compute velocities
    movsd %xmm1, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, %xmm1
    
    movsd %xmm2, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, %xmm2
    
    movsd %xmm3, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, %xmm3
    
    # Compute total energy per mass
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, %xmm4
    
    # Apply minimum to total energy
    maxsd -56(%rbp), %xmm4
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    
    # Divide by 2 for kinetic energy
    mov $2, %r10d
    cvtsi2sd %r10d, %xmm6
    divsd %xmm6, %xmm7
    
    # Compute internal energy
    movsd %xmm4, %xmm6
    subsd %xmm7, %xmm6
    
    # Apply minimum to internal energy
    maxsd -56(%rbp), %xmm6
    
    # Store back to s[6*i:6*i+6]
    movsd %xmm0, (%rdx, %rax)      # new_rho
    movsd %xmm1, 8(%rdx, %rax)     # new_vx
    movsd %xmm2, 16(%rdx, %rax)    # new_vy
    movsd %xmm3, 24(%rdx, %rax)    # new_vz
    movsd %xmm4, 32(%rdx, %rax)    # new_e_total
    movsd %xmm6, 40(%rdx, %rax)    # new_e_internal
    
    inc %r8
    jmp .cell_loop
    
.exit:
    leave
    ret
