.global spark_rkupdate

.text
spark_rkupdate:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    
    mov r12, rdi            # n
    mov r13, rsi            # s0
    mov r14, rdx            # s
    mov r15, rcx            # flux
    
    movsd [rsp], xmm0       # dt
    movsd [rsp + 8], xmm1   # dx
    movsd [rsp + 16], xmm2  # c1
    movsd [rsp + 24], xmm3  # c2
    movsd [rsp + 32], xmm4  # c3
    
    movsd xmm5, xmm4
    mulsd xmm5, xmm0
    divsd xmm5, xmm1
    movsd [rsp + 40], xmm5  # c3dt/dx
    
    movsd xmm6, [rbp + 16]  # smalldens
    movsd xmm7, [rbp + 24]  # smalle
    movsd [rsp + 48], xmm6
    movsd [rsp + 56], xmm7
    
    xor r8, r8
    
.cell_loop:
    cmp r8, r12
    jge .cell_loop_end
    
    mov r9, r8
    imul r9, 6
    mov r10, r8
    imul r10, 5
    
    # Load s0
    movsd xmm0, [r13 + r9*8]
    movsd xmm1, [r13 + r9*8 + 8]
    movsd xmm2, [r13 + r9*8 + 16]
    movsd xmm3, [r13 + r9*8 + 24]
    movsd xmm4, [r13 + r9*8 + 32]
    
    # Load s
    movsd xmm8, [r14 + r9*8]
    movsd xmm9, [r14 + r9*8 + 8]
    movsd xmm10, [r14 + r9*8 + 16]
    movsd xmm11, [r14 + r9*8 + 24]
    movsd xmm12, [r14 + r9*8 + 32]
    
    # U0 conserved
    movapd xmm5, xmm0       # U0_mass = rho0
    movsd xmm6, xmm0
    mulsd xmm6, xmm1        # U0_momx
    movapd [rsp + 64], xmm6
    
    movsd xmm6, xmm0
    mulsd xmm6, xmm2        # U0_momy
    movapd [rsp + 72], xmm6
    
    movsd xmm6, xmm0
    mulsd xmm6, xmm3        # U0_momz
    movapd [rsp + 80], xmm6
    
    movsd xmm6, xmm0
    mulsd xmm6, xmm4        # U0_energy
    movapd [rsp + 88], xmm6
    
    # U conserved  
    movapd xmm0, xmm8       # U_mass = rho
    movsd xmm6, xmm8
    mulsd xmm6, xmm9        # U_momx
    
    movsd xmm13, xmm8
    mulsd xmm13, xmm10      # U_momy
    
    movsd xmm14, xmm8
    mulsd xmm14, xmm11      # U_momz
    
    movsd xmm15, xmm8
    mulsd xmm15, xmm12      # U_energy
    
    # Load flux values
    movsd xmm1, [r15 + r10*8]
    movsd xmm2, [r15 + r10*8 + 8]
    movsd xmm3, [r15 + r10*8 + 16]
    movsd xmm4, [r15 + r10*8 + 24]
    movsd xmm7, [r15 + r10*8 + 32]
    
    add r10, 5
    movsd xmm8, [r15 + r10*8]
    movsd xmm9, [r15 + r10*8 + 8]
    movsd xmm10, [r15 + r10*8 + 16]
    movsd xmm11, [r15 + r10*8 + 24]
    movsd xmm12, [r15 + r10*8 + 32]
    
    # Flux differences
    subsd xmm8, xmm1        # flux_mass_right - flux_mass_left
    subsd xmm9, xmm2        # flux_momx_right - flux_momx_left
    subsd xmm10, xmm3       # flux_momy_right - flux_momy_left
    subsd xmm11, xmm4       # flux_momz_right - flux_momz_left
    subsd xmm12, xmm7       # flux_energy_right - flux_energy_left
    
    # Multiply by c3*dt/dx
    movsd xmm1, [rsp + 40]
    movsd xmm2, xmm8
    mulsd xmm2, xmm1
    movsd xmm8, xmm2
    
    movsd xmm2, xmm9
    mulsd xmm2, xmm1
    movsd xmm9, xmm2
    
    movsd xmm2, xmm10
    mulsd xmm2, xmm1
    movsd xmm10, xmm2
    
    movsd xmm2, xmm11
    mulsd xmm2, xmm1
    movsd xmm11, xmm2
    
    movsd xmm2, xmm12
    mulsd xmm2, xmm1
    movsd xmm12, xmm2
    
    # Update conserved: new = c1*U0 + c2*U - c3*dt/dx*dflux
    movsd xmm1, [rsp + 16]  # c1
    movsd xmm2, [rsp + 24]  # c2
    
    movsd xmm3, [rsp]       # U0_mass stored earlier
    movsd xmm4, xmm5        # U_mass
    movsd xmm13, xmm3
    mulsd xmm13, xmm1
    movsd xmm14, xmm4
    mulsd xmm14, xmm2
    addsd xmm13, xmm14
    subsd xmm13, xmm8
    
    # Apply minimum
    movsd xmm3, [rsp + 48]  # smalldens
    maxsd xmm13, xmm3       # new_mass
    
    movsd xmm3, [rsp + 64]  # U0_momx
    movsd xmm4, xmm6        # U_momx
    movsd xmm14, xmm3
    mulsd xmm14, xmm1
    movsd xmm15, xmm4
    mulsd xmm15, xmm2
    addsd xmm14, xmm15
    subsd xmm14, xmm9       # new_momx
    
    movsd xmm3, [rsp + 72]  # U0_momy
    movsd xmm4, [rsp + 80]  # temp for momy calc
    movsd xmm15, xmm13      # xmm15 = xmm13
    
    movsd xmm8, [rsp + 72]  # U0_momy
    movsd xmm7, xmm13
    movsd xmm11_val, xmm8
    mulsd xmm11_val, xmm1
    movsd xmm12_val, xmm13
    mulsd xmm12_val, xmm2
    addsd xmm11_val, xmm12_val
    subsd xmm11_val, xmm10  # new_momy
    
    movsd xmm8, [rsp + 80]  # U0_momz
    movsd xmm11_val, xmm8
    mulsd xmm11_val, xmm1
    movsd xmm12_val, xmm13
    mulsd xmm12_val, xmm2
    addsd xmm11_val, xmm12_val
    subsd xmm11_val, xmm11  # new_momz
    
    movsd xmm8, [rsp + 88]  # U0_energy
    movsd xmm11_val, xmm8
    mulsd xmm11_val, xmm1
    movsd xmm12_val, xmm15
    mulsd xmm12_val, xmm2
    addsd xmm11_val, xmm12_val
    subsd xmm11_val, xmm12  # new_energy
    
    # Compute new velocities and energy
    movsd xmm0, xmm14
    divsd xmm0, xmm13       # new_vx = new_momx / new_mass
    
    movsd xmm1, xmm11_val
    divsd xmm1, xmm13       # new_vy = new_momy / new_mass
    
    movsd xmm2, xmm11_val
    divsd xmm2, xmm13       # new_vz = new_momz / new_mass
    
    movsd xmm3, xmm11_val
    divsd xmm3, xmm13       # new_e = new_energy / new_mass
    
    movsd xmm4, [rsp + 56]  # smalle
    maxsd xmm3, xmm4        # new_e >= smalle
    
    # Compute kinetic energy
    movsd xmm5, xmm0
    mulsd xmm5, xmm0        # vx^2
    movsd xmm6, xmm1
    mulsd xmm6, xmm1        # vy^2
    addsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, xmm2        # vz^2
    addsd xmm5, xmm6
    movsd xmm6, [rsp - 8]   # 0.5
    
    # Actually 0.5 not available, compute it
    movsd xmm6, xmm5
    mulsd xmm6, xmm6        # This is wrong, need actual 0.5
    
    # Let me use a different approach
    mov rax, 0x3fe0000000000000  # 0.5 as double
    movq xmm6, rax
    mulsd xmm5, xmm6        # 0.5 * (vx^2 + vy^2 + vz^2)
    
    # new_ie = new_e - 0.5 * v^2
    movsd xmm7, xmm3
    subsd xmm7, xmm5        # new_ie
    movsd xmm8, [rsp + 56]  # smalle
    maxsd xmm7, xmm8        # new_ie >= smalle
    
    # Store results
    mov r11, r8
    imul r11, 6
    
    movsd [r14 + r11*8], xmm13      # new_rho
    movsd [r14 + r11*8 + 8], xmm0   # new_vx
    movsd [r14 + r11*8 + 16], xmm1  # new_vy
    movsd [r14 + r11*8 + 24], xmm2  # new_vz
    movsd [r14 + r11*8 + 32], xmm3  # new_e
    movsd [r14 + r11*8 + 40], xmm7  # new_ie
    
    inc r8
    jmp .cell_loop
    
.cell_loop_end:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
