.globl spark_rkupdate
spark_rkupdate:
    # Arguments:
    # edi: n
    # rsi: s0 (input state)
    # rdx: s (state array to update)
    # rcx: flux
    # xmm0: dt
    # xmm1: dx
    # xmm2: c1
    # xmm3: c2
    # xmm4: c3
    # xmm5: smalldens
    # xmm6: smalle
    
    push rbx
    push r12
    push r13
    
    sub rsp, 128
    
    # Save parameters to stack (we need registers for computation)
    movsd [rsp + 0], xmm0   # dt
    movsd [rsp + 8], xmm1   # dx
    movsd [rsp + 16], xmm2  # c1
    movsd [rsp + 24], xmm3  # c2
    movsd [rsp + 32], xmm4  # c3
    movsd [rsp + 40], xmm5  # smalldens
    movsd [rsp + 48], xmm6  # smalle
    
    # Precompute theta = c3 * dt
    movsd xmm7, xmm4
    mulsd xmm7, xmm0
    movsd [rsp + 56], xmm7  # theta
    
    # Precompute 1/dx
    mov rax, 0x3ff0000000000000
    movq xmm7, rax
    divsd xmm7, xmm1
    movsd [rsp + 64], xmm7  # 1/dx
    
    xor r12d, r12d          # i = 0
    
.cell_loop:
    cmp r12d, edi
    jge .cell_loop_end
    
    # Calculate indices
    mov rax, r12
    mov r13, r12
    imul rax, 48            # 6 * sizeof(double)
    imul r13, 40            # 5 * sizeof(double)
    
    # Load s0[i]
    movsd xmm8, [rsi + rax]         # rho0
    movsd xmm9, [rsi + rax + 8]     # vx0
    movsd xmm10, [rsi + rax + 16]   # vy0
    movsd xmm11, [rsi + rax + 24]   # vz0
    movsd xmm12, [rsi + rax + 32]   # q0
    
    # Compute a*U0 (conservative vector from s0)
    movsd xmm0, [rsp + 16]  # c1
    
    movsd xmm1, xmm8
    mulsd xmm1, xmm0        # a*rho0
    
    movsd xmm2, xmm8
    mulsd xmm2, xmm9
    mulsd xmm2, xmm0        # a*rho0*vx0
    
    movsd xmm3, xmm8
    mulsd xmm3, xmm10
    mulsd xmm3, xmm0        # a*rho0*vy0
    
    movsd xmm4, xmm8
    mulsd xmm4, xmm11
    mulsd xmm4, xmm0        # a*rho0*vz0
    
    movsd xmm5, xmm8
    mulsd xmm5, xmm12
    mulsd xmm5, xmm0        # a*rho0*q0
    
    # Save a*U0 to stack
    movsd [rsp + 72], xmm1
    movsd [rsp + 80], xmm2
    movsd [rsp + 88], xmm3
    movsd [rsp + 96], xmm4
    movsd [rsp + 104], xmm5
    
    # Load s[i]
    movsd xmm8, [rdx + rax]         # rhos
    movsd xmm9, [rdx + rax + 8]     # vxs
    movsd xmm10, [rdx + rax + 16]   # vys
    movsd xmm11, [rdx + rax + 24]   # vzs
    movsd xmm12, [rdx + rax + 32]   # qs
    
    # Compute b*Us and add to a*U0
    movsd xmm0, [rsp + 24]  # c2
    
    movsd xmm1, [rsp + 72]  # a*rho0
    movsd xmm2, xmm8
    mulsd xmm2, xmm0        # b*rhos
    addsd xmm1, xmm2
    
    movsd xmm2, [rsp + 80]  # a*rho0*vx0
    movsd xmm3, xmm8
    mulsd xmm3, xmm9
    mulsd xmm3, xmm0        # b*rhos*vxs
    addsd xmm2, xmm3
    
    movsd xmm3, [rsp + 88]  # a*rho0*vy0
    movsd xmm4, xmm8
    mulsd xmm4, xmm10
    mulsd xmm4, xmm0        # b*rhos*vys
    addsd xmm3, xmm4
    
    movsd xmm4, [rsp + 96]  # a*rho0*vz0
    movsd xmm5, xmm8
    mulsd xmm5, xmm11
    mulsd xmm5, xmm0        # b*rhos*vzs
    addsd xmm4, xmm5
    
    movsd xmm5, [rsp + 104] # a*rho0*q0
    movsd xmm6, xmm8
    mulsd xmm6, xmm12
    mulsd xmm6, xmm0        # b*rhos*qs
    addsd xmm5, xmm6
    
    # Save (a*U0 + b*Us) to stack
    movsd [rsp + 72], xmm1
    movsd [rsp + 80], xmm2
    movsd [rsp + 88], xmm3
    movsd [rsp + 96], xmm4
    movsd [rsp + 104], xmm5
    
    # Load and compute flux divergence
    movsd xmm6, [rcx + r13]         # flux[i].mass
    movsd xmm7, [rcx + r13 + 8]     # flux[i].mx
    movsd xmm8, [rcx + r13 + 16]    # flux[i].my
    movsd xmm9, [rcx + r13 + 24]    # flux[i].mz
    movsd xmm10, [rcx + r13 + 32]   # flux[i].E
    
    # Load flux[i+1]
    mov r8, r13
    add r8, 40              # 5*8
    movsd xmm11, [rcx + r8]         # flux[i+1].mass
    movsd xmm12, [rcx + r8 + 8]     # flux[i+1].mx
    movsd xmm13, [rcx + r8 + 16]    # flux[i+1].my
    movsd xmm14, [rcx + r8 + 24]    # flux[i+1].mz
    movsd xmm15, [rcx + r8 + 32]    # flux[i+1].E
    
    # Compute (F+ - F-) * (theta / dx)
    subsd xmm11, xmm6
    subsd xmm12, xmm7
    subsd xmm13, xmm8
    subsd xmm14, xmm9
    subsd xmm15, xmm10
    
    movsd xmm0, [rsp + 64]  # 1/dx
    movsd xmm1, [rsp + 56]  # theta
    
    mulsd xmm11, xmm0
    mulsd xmm12, xmm0
    mulsd xmm13, xmm0
    mulsd xmm14, xmm0
    mulsd xmm15, xmm0
    
    mulsd xmm11, xmm1
    mulsd xmm12, xmm1
    mulsd xmm13, xmm1
    mulsd xmm14, xmm1
    mulsd xmm15, xmm1
    
    # Compute U = (a*U0 + b*Us) - theta*DF
    movsd xmm0, [rsp + 72]
    subsd xmm0, xmm11       # rho~
    
    movsd xmm1, [rsp + 80]
    subsd xmm1, xmm12       # m~_x
    
    movsd xmm2, [rsp + 88]
    subsd xmm2, xmm13       # m~_y
    
    movsd xmm3, [rsp + 96]
    subsd xmm3, xmm14       # m~_z
    
    movsd xmm4, [rsp + 104]
    subsd xmm4, xmm15       # E~
    
    # Save U to stack
    movsd [rsp + 72], xmm0
    movsd [rsp + 80], xmm1
    movsd [rsp + 88], xmm2
    movsd [rsp + 96], xmm3
    movsd [rsp + 104], xmm4
    
    # Compute outputs
    # rho+ = max(rho~, smalldens)
    movsd xmm5, [rsp + 40]  # smalldens
    maxsd xmm0, xmm5
    movsd [rsp + 72], xmm0  # rho+ saved
    
    # u+ = m~ / rho+
    movsd xmm5, [rsp + 80]  # m~_x
    divsd xmm5, xmm0
    movsd [rsp + 80], xmm5  # u+_x saved
    
    movsd xmm6, [rsp + 88]  # m~_y
    divsd xmm6, xmm0
    movsd [rsp + 88], xmm6  # u+_y saved
    
    movsd xmm7, [rsp + 96]  # m~_z
    divsd xmm7, xmm0
    movsd [rsp + 96], xmm7  # u+_z saved
    
    # q+ = max(smalle, E~ / rho+)
    movsd xmm1, [rsp + 104] # E~
    divsd xmm1, xmm0
    movsd xmm2, [rsp + 48]  # smalle
    maxsd xmm1, xmm2
    movsd [rsp + 104], xmm1 # q+ saved
    
    # k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
    movsd xmm1, [rsp + 80]  # u+_x
    mulsd xmm1, xmm1        # u+_x^2
    
    movsd xmm2, [rsp + 88]  # u+_y
    mulsd xmm2, xmm2        # u+_y^2
    addsd xmm1, xmm2
    
    movsd xmm2, [rsp + 96]  # u+_z
    mulsd xmm2, xmm2        # u+_z^2
    addsd xmm1, xmm2
    
    mov r8, 0x3fe0000000000000  # 0.5
    movq xmm2, r8
    mulsd xmm1, xmm2        # k+
    
    # e+ = max(smalle, q+ - k+)
    movsd xmm2, [rsp + 104] # q+
    subsd xmm2, xmm1        # q+ - k+
    movsd xmm3, [rsp + 48]  # smalle
    maxsd xmm2, xmm3        # e+
    
    # Store results to s[i]
    movsd xmm0, [rsp + 72]  # rho+
    movsd xmm1, [rsp + 80]  # u+_x
    movsd xmm3, [rsp + 88]  # u+_y
    movsd xmm4, [rsp + 96]  # u+_z
    movsd xmm5, [rsp + 104] # q+
    
    movsd [rdx + rax], xmm0         # s[i].rho = rho+
    movsd [rdx + rax + 8], xmm1     # s[i].vx = u+_x
    movsd [rdx + rax + 16], xmm3    # s[i].vy = u+_y
    movsd [rdx + rax + 24], xmm4    # s[i].vz = u+_z
    movsd [rdx + rax + 32], xmm5    # s[i].q = q+
    movsd [rdx + rax + 40], xmm2    # s[i].e = e+
    
    inc r12d
    jmp .cell_loop
    
.cell_loop_end:
    add rsp, 128
    pop r13
    pop r12
    pop rbx
    ret
