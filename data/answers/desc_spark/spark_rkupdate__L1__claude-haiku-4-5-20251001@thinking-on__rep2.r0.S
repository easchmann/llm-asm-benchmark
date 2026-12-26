.section .rodata
.align 8
.LC0: .double 0.5

.text
.globl spark_rkupdate

spark_rkupdate:
    # Arguments:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # [rsp+8] = smalldens, [rsp+16] = smalle
    
    push rbp
    mov rbp, rsp
    sub rsp, 160
    
    # Save floating point arguments
    movsd [rbp-8], xmm0         # dt
    movsd [rbp-16], xmm1        # dx
    movsd [rbp-24], xmm2        # c1
    movsd [rbp-32], xmm3        # c2
    movsd [rbp-40], xmm4        # c3
    
    # Save integer arguments
    mov [rbp-48], rdi           # n
    mov [rbp-56], rsi           # s0
    mov [rbp-64], rdx           # s
    mov [rbp-72], rcx           # flux
    
    xor r8, r8                  # i = 0 (loop counter)
    
.loop_cells:
    mov rax, [rbp-48]           # rax = n
    cmp r8, rax
    jge .end_loop
    
    # Calculate indices: ri = 6*i, fi = 5*i
    mov r9, r8
    imul r9, 6
    mov r10, r8
    imul r10, 5
    
    # Load s0[6*i + 0..4]
    mov rax, [rbp-56]
    movsd xmm5, [rax+r9*8]      # rho0
    movsd xmm6, [rax+r9*8+8]    # vx0
    movsd xmm7, [rax+r9*8+16]   # vy0
    movsd xmm8, [rax+r9*8+24]   # vz0
    movsd xmm9, [rax+r9*8+32]   # E0
    
    # Load s[6*i + 0..4]
    mov rax, [rbp-64]
    movsd xmm10, [rax+r9*8]     # rho
    movsd xmm11, [rax+r9*8+8]   # vx
    movsd xmm12, [rax+r9*8+16]  # vy
    movsd xmm13, [rax+r9*8+24]  # vz
    movsd xmm14, [rax+r9*8+32]  # E
    
    # Compute conserved U0[0..4]
    movsd [rbp-80], xmm5        # U0[0] = rho0
    movsd xmm0, xmm5
    mulsd xmm0, xmm6
    movsd [rbp-88], xmm0        # U0[1] = rho0*vx0
    movsd xmm0, xmm5
    mulsd xmm0, xmm7
    movsd [rbp-96], xmm0        # U0[2] = rho0*vy0
    movsd xmm0, xmm5
    mulsd xmm0, xmm8
    movsd [rbp-104], xmm0       # U0[3] = rho0*vz0
    movsd xmm0, xmm5
    mulsd xmm0, xmm9
    movsd [rbp-112], xmm0       # U0[4] = rho0*E0
    
    # Compute conserved Us[0..4]
    movsd [rbp-120], xmm10      # Us[0] = rho
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    movsd [rbp-128], xmm0       # Us[1] = rho*vx
    movsd xmm0, xmm10
    mulsd xmm0, xmm12
    movsd [rbp-136], xmm0       # Us[2] = rho*vy
    movsd xmm0, xmm10
    mulsd xmm0, xmm13
    movsd [rbp-144], xmm0       # Us[3] = rho*vz
    movsd xmm0, xmm10
    mulsd xmm0, xmm14
    movsd [rbp-152], xmm0       # Us[4] = rho*E
    
    # Precompute dt/dx
    movsd xmm0, [rbp-8]
    movsd xmm1, [rbp-16]
    divsd xmm0, xmm1
    movsd [rbp-160], xmm0
    
    # Compute W[0..4]
    xor r11, r11                # k = 0
    
.loop_components:
    cmp r11, 5
    jge .end_components
    
    # Load U0[k], Us[k]
    movsd xmm0, [rbp-80+r11*8]  # U0[k]
    movsd xmm1, [rbp-120+r11*8] # Us[k]
    
    # Load flux values
    mov rax, [rbp-72]
    mov rbx, r10
    add rbx, r11
    movsd xmm2, [rax+rbx*8]     # flux[5*i+k]
    
    mov rax, [rbp-72]
    mov rbx, r10
    add rbx, 5
    add rbx, r11
    movsd xmm3, [rax+rbx*8]     # flux[5*(i+1)+k]
    
    # flux_diff = flux[5*(i+1)+k] - flux[5*i+k]
    subsd xmm3, xmm2
    
    # Compute W[k] = c1*U0[k] + c2*Us[k] - c3*(dt/dx)*flux_diff
    movsd xmm4, [rbp-24]        # c1
    mulsd xmm4, xmm0            # c1*U0[k]
    
    movsd xmm5, [rbp-32]        # c2
    mulsd xmm5, xmm1            # c2*Us[k]
    addsd xmm4, xmm5
    
    movsd xmm5, [rbp-40]        # c3
    movsd xmm6, [rbp-160]       # dt/dx
    mulsd xmm5, xmm6            # c3*(dt/dx)
    mulsd xmm5, xmm3            # c3*(dt/dx)*flux_diff
    negsd xmm5                   # -c3*(dt/dx)*flux_diff
    
    addsd xmm4, xmm5            # W[k]
    movsd [rsp+r11*8], xmm4
    
    inc r11
    jmp .loop_components
    
.end_components:
    # Compute final values from W[0..4]
    
    # rho' = max(W[0], smalldens)
    movsd xmm0, [rsp]
    movsd xmm1, [rbp+16]
    maxsd xmm0, xmm1
    movsd [rsp+40], xmm0
    
    # vx' = W[1] / rho'
    movsd xmm0, [rsp+8]
    movsd xmm1, [rsp+40]
    divsd xmm0, xmm1
    movsd [rsp+48], xmm0
    
    # vy' = W[2] / rho'
    movsd xmm0, [rsp+16]
    movsd xmm1, [rsp+40]
    divsd xmm0, xmm1
    movsd [rsp+56], xmm0
    
    # vz' = W[3] / rho'
    movsd xmm0, [rsp+24]
    movsd xmm1, [rsp+40]
    divsd xmm0, xmm1
    movsd [rsp+64], xmm0
    
    # E' = max(W[4]/rho', smalle)
    movsd xmm0, [rsp+32]
    movsd xmm1, [rsp+40]
    divsd xmm0, xmm1
    movsd xmm1, [rbp+24]
    maxsd xmm0, xmm1
    movsd [rsp+72], xmm0
    
    # Compute kinetic energy: 0.5 * (vx'^2 + vy'^2 + vz'^2)
    movsd xmm0, [rsp+48]
    mulsd xmm0, xmm0
    movsd xmm1, [rsp+56]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rsp+64]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rel .LC0]
    mulsd xmm0, xmm1
    movsd [rsp+80], xmm0
    
    # e' = max(E' - KE, smalle)
    movsd xmm0, [rsp+72]
    subsd xmm0, [rsp+80]
    movsd xmm1, [rbp+24]
    maxsd xmm0, xmm1
    movsd [rsp+88], xmm0
    
    # Store results back to s[6*i + 0..5]
    mov r9, r8
    imul r9, 6
    mov rax, [rbp-64]
    
    movsd xmm0, [rsp+40]
    movsd [rax+r9*8], xmm0      # rho'
    movsd xmm0, [rsp+48]
    movsd [rax+r9*8+8], xmm0    # vx'
    movsd xmm0, [rsp+56]
    movsd [rax+r9*8+16], xmm0   # vy'
    movsd xmm0, [rsp+64]
    movsd [rax+r9*8+24], xmm0   # vz'
    movsd xmm0, [rsp+72]
    movsd [rax+r9*8+32], xmm0   # E'
    movsd xmm0, [rsp+88]
    movsd [rax+r9*8+40], xmm0   # e'
    
    inc r8
    jmp .loop_cells
    
.end_loop:
    add rsp, 160
    pop rbp
    ret
