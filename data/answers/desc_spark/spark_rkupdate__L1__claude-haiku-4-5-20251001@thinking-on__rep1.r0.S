.globl spark_rkupdate
spark_rkupdate:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    sub rsp, 104
    
    # Local variable layout (offsets from rsp):
    # [rsp+0]: W[4]
    # [rsp+8]: W[3]
    # [rsp+16]: W[2]
    # [rsp+24]: W[1]
    # [rsp+32]: W[0]
    # [rsp+40]: E_s
    # [rsp+48]: vz_s
    # [rsp+56]: 0.5 constant
    # [rsp+64]: smalle
    # [rsp+72]: smalldens
    # [rsp+80]: scale = -c3*dt/dx
    # [rsp+88]: c2
    # [rsp+96]: c1
    
    # Save scalar arguments
    movsd [rsp+96], xmm2   # c1
    movsd [rsp+88], xmm3   # c2
    movsd [rsp+64], xmm6   # smalle
    movsd [rsp+72], xmm5   # smalldens
    
    # Compute scale = -c3 * dt / dx
    movsd xmm7, xmm4       # c3
    mulsd xmm7, xmm0       # c3 * dt
    divsd xmm7, xmm1       # c3 * dt / dx
    negsd xmm7             # -c3 * dt / dx
    movsd [rsp+80], xmm7   # Save scale
    
    # Store 0.5 constant
    mov rax, 0x3fc0000000000000
    mov [rsp+56], rax
    
    test rdi, rdi
    jz .done
    
    xor r8, r8             # i = 0
    
.loop:
    cmp r8, rdi
    jge .done
    
    # Compute array indices: r9 = 6*i, r10 = 5*i
    mov r9, r8
    imul r9, 6
    mov r10, r8
    imul r10, 5
    
    # Load from s0[6*i]
    movsd xmm8, [rsi + r9*8]        # rho0
    movsd xmm9, [rsi + r9*8 + 8]    # vx0
    movsd xmm10, [rsi + r9*8 + 16]  # vy0
    movsd xmm11, [rsi + r9*8 + 24]  # vz0
    movsd xmm12, [rsi + r9*8 + 32]  # E0
    
    # Load from s[6*i]
    movsd xmm13, [rdx + r9*8]       # rho
    movsd xmm14, [rdx + r9*8 + 8]   # vx
    movsd xmm15, [rdx + r9*8 + 16]  # vy
    movsd xmm0, [rdx + r9*8 + 24]   # vz
    movsd xmm1, [rdx + r9*8 + 32]   # E
    
    # Save vz and E from s for later use
    movsd [rsp+48], xmm0
    movsd [rsp+40], xmm1
    
    # Compute W[0] = c1*rho0 + c2*rho + scale*(flux[i+1][0] - flux[i][0])
    movsd xmm2, [rsp+96]
    movsd xmm0, xmm8
    mulsd xmm0, xmm2
    movsd xmm2, [rsp+88]
    movsd xmm1, xmm13
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, [rcx + r10*8]
    movsd xmm2, [rcx + r10*8 + 40]
    subsd xmm2, xmm1
    movsd xmm1, [rsp+80]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [rsp+32], xmm0
    
    # Compute W[1] = c1*rho0*vx0 + c2*rho*vx + scale*(flux[i+1][1] - flux[i][1])
    movsd xmm2, [rsp+96]
    movsd xmm0, xmm8
    mulsd xmm0, xmm9
    mulsd xmm0, xmm2
    movsd xmm2, [rsp+88]
    movsd xmm1, xmm13
    mulsd xmm1, xmm14
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, [rcx + r10*8 + 8]
    movsd xmm2, [rcx + r10*8 + 48]
    subsd xmm2, xmm1
    movsd xmm1, [rsp+80]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [rsp+24], xmm0
    
    # Compute W[2] = c1*rho0*vy0 + c2*rho*vy + scale*(flux[i+1][2] - flux[i][2])
    movsd xmm2, [rsp+96]
    movsd xmm0, xmm8
    mulsd xmm0, xmm10
    mulsd xmm0, xmm2
    movsd xmm2, [rsp+88]
    movsd xmm1, xmm13
    mulsd xmm1, xmm15
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, [rcx + r10*8 + 16]
    movsd xmm2, [rcx + r10*8 + 56]
    subsd xmm2, xmm1
    movsd xmm1, [rsp+80]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [rsp+16], xmm0
    
    # Compute W[3] = c1*rho0*vz0 + c2*rho*vz + scale*(flux[i+1][3] - flux[i][3])
    movsd xmm2, [rsp+96]
    movsd xmm0, xmm8
    movsd xmm1, [rsi + r9*8 + 24]
    mulsd xmm0, xmm1
    mulsd xmm0, xmm2
    movsd xmm2, [rsp+88]
    movsd xmm1, xmm13
    movsd xmm3, [rsp+48]
    mulsd xmm1, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, [rcx + r10*8 + 24]
    movsd xmm2, [rcx + r10*8 + 64]
    subsd xmm2, xmm1
    movsd xmm1, [rsp+80]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [rsp+8], xmm0
    
    # Compute W[4] = c1*rho0*E0 + c2*rho*E + scale*(flux[i+1][4] - flux[i][4])
    movsd xmm2, [rsp+96]
    movsd xmm0, xmm8
    mulsd xmm0, xmm12
    mulsd xmm0, xmm2
    movsd xmm2, [rsp+88]
    movsd xmm1, xmm13
    movsd xmm3, [rsp+40]
    mulsd xmm1, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, [rcx + r10*8 + 32]
    movsd xmm2, [rcx + r10*8 + 72]
    subsd xmm2, xmm1
    movsd xmm1, [rsp+80]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [rsp+0], xmm0
    
    # Compute new primitives from W
    # rho_new = max(W[0], smalldens)
    movsd xmm0, [rsp+32]
    movsd xmm1, [rsp+72]
    maxsd xmm0, xmm1
    
    # vx_new = W[1] / rho_new
    movsd xmm1, [rsp+24]
    divsd xmm1, xmm0
    
    # vy_new = W[2] / rho_new
    movsd xmm2, [rsp+16]
    divsd xmm2, xmm0
    
    # vz_new = W[3] / rho_new
    movsd xmm3, [rsp+8]
    divsd xmm3, xmm0
    
    # E_new = max(W[4] / rho_new, smalle)
    movsd xmm4, [rsp+0]
    divsd xmm4, xmm0
    movsd xmm5, [rsp+64]
    maxsd xmm4, xmm5
    
    # Compute kinetic energy: 0.5 * (vx_new^2 + vy_new^2 + vz_new^2)
    movsd xmm6, xmm1
    mulsd xmm6, xmm1
    movsd xmm7, xmm2
    mulsd xmm7, xmm2
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, xmm3
    addsd xmm6, xmm7
    movsd xmm7, [rsp+56]
    mulsd xmm6, xmm7
    
    # e_new = max(E_new - KE, smalle)
    movsd xmm7, xmm4
    subsd xmm7, xmm6
    maxsd xmm7, xmm5
    
    # Store results back to s[6*i]
    movsd [rdx + r9*8], xmm0         # rho_new
    movsd [rdx + r9*8 + 8], xmm1     # vx_new
    movsd [rdx + r9*8 + 16], xmm2    # vy_new
    movsd [rdx + r9*8 + 24], xmm3    # vz_new
    movsd [rdx + r9*8 + 32], xmm4    # E_new
    movsd [rdx + r9*8 + 40], xmm7    # e_new
    
    inc r8
    jmp .loop
    
.done:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
