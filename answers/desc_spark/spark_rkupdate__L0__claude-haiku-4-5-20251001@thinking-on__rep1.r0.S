.globl spark_rkupdate
.section .text
spark_rkupdate:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Allocate stack space for local variables:
    # Parameters: dt, dx, c1, c2, c3, smalldens, smalle (56 bytes)
    # r: 8 bytes
    # half (0.5): 8 bytes
    # u0[5]: 40 bytes
    # us[5]: 40 bytes
    # u[5]: 40 bytes
    # Total: 192 bytes
    sub rsp, 192
    
    mov r12, rdi        # n
    mov r13, rsi        # s0
    mov r14, rdx        # s
    mov r15, rcx        # flux
    
    # Save parameters to stack
    movsd [rsp], xmm0   # dt @ 0
    movsd [rsp+8], xmm1 # dx @ 8
    movsd [rsp+16], xmm2 # c1 @ 16
    movsd [rsp+24], xmm3 # c2 @ 24
    movsd [rsp+32], xmm4 # c3 @ 32
    movsd [rsp+40], xmm5 # smalldens @ 40
    movsd [rsp+48], xmm6 # smalle @ 48
    
    # Compute r = dt / dx
    movsd xmm0, [rsp]
    movsd xmm1, [rsp+8]
    divsd xmm0, xmm1
    movsd [rsp+56], xmm0 # r @ 56
    
    # Compute 0.5 constant
    mov rax, 1
    cvtsi2sd xmm0, rax
    mov rax, 2
    cvtsi2sd xmm1, rax
    divsd xmm0, xmm1
    movsd [rsp+64], xmm0 # half @ 64
    
    xor rbx, rbx        # i = 0
    
main_loop:
    cmp rbx, r12
    jge loop_exit
    
    # Calculate addresses
    mov rax, rbx
    imul rax, 48        # 6 * 8 = 48 bytes per cell
    lea r8, [r13 + rax] # r8 = &s0[6*i]
    lea r9, [r14 + rax] # r9 = &s[6*i]
    
    mov rax, rbx
    imul rax, 40        # 5 * 8 = 40 bytes per face
    lea r10, [r15 + rax]    # r10 = &flux[5*i]
    lea r11, [r10 + 40]     # r11 = &flux[5*(i+1)]
    
    # Load and compute u0[v] from s0
    movsd xmm0, [r8]
    movsd xmm1, [r8+8]
    movsd xmm2, [r8+16]
    movsd xmm3, [r8+24]
    movsd xmm4, [r8+32]
    
    movsd [rsp+72], xmm0    # u0[0] = s0[DENS]
    movsd xmm7, xmm0
    mulsd xmm7, xmm1
    movsd [rsp+80], xmm7    # u0[1] = s0[DENS]*s0[VELX]
    movsd xmm7, xmm0
    mulsd xmm7, xmm2
    movsd [rsp+88], xmm7    # u0[2] = s0[DENS]*s0[VELY]
    movsd xmm7, xmm0
    mulsd xmm7, xmm3
    movsd [rsp+96], xmm7    # u0[3] = s0[DENS]*s0[VELZ]
    movsd xmm7, xmm0
    mulsd xmm7, xmm4
    movsd [rsp+104], xmm7   # u0[4] = s0[DENS]*s0[ENER]
    
    # Load and compute us[v] from s
    movsd xmm0, [r9]
    movsd xmm1, [r9+8]
    movsd xmm2, [r9+16]
    movsd xmm3, [r9+24]
    movsd xmm4, [r9+32]
    
    movsd [rsp+112], xmm0   # us[0] = s[DENS]
    movsd xmm7, xmm0
    mulsd xmm7, xmm1
    movsd [rsp+120], xmm7   # us[1] = s[DENS]*s[VELX]
    movsd xmm7, xmm0
    mulsd xmm7, xmm2
    movsd [rsp+128], xmm7   # us[2] = s[DENS]*s[VELY]
    movsd xmm7, xmm0
    mulsd xmm7, xmm3
    movsd [rsp+136], xmm7   # us[3] = s[DENS]*s[VELZ]
    movsd xmm7, xmm0
    mulsd xmm7, xmm4
    movsd [rsp+144], xmm7   # us[4] = s[DENS]*s[ENER]
    
    # Load constants for RK update
    movsd xmm5, [rsp+16]    # c1
    movsd xmm6, [rsp+24]    # c2
    movsd xmm7, [rsp+32]    # c3
    movsd xmm8, [rsp+56]    # r
    
    # Compute u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v] - fl[v])
    # Loop over v = 0..4
    mov rcx, 0
    
u_loop:
    cmp rcx, 5
    jge u_loop_end
    
    mov rax, rcx
    imul rax, 8
    
    movsd xmm0, [rsp+72+rax]    # u0[v]
    mulsd xmm0, xmm5             # c1*u0[v]
    movsd xmm1, [rsp+112+rax]   # us[v]
    mulsd xmm1, xmm6             # c2*us[v]
    addsd xmm0, xmm1             # c1*u0[v] + c2*us[v]
    
    movsd xmm1, [r10+rax]        # fl[v]
    movsd xmm2, [r11+rax]        # fr[v]
    subsd xmm2, xmm1             # fr[v] - fl[v]
    mulsd xmm2, xmm8             # r*(fr[v] - fl[v])
    mulsd xmm2, xmm7             # c3*r*(fr[v] - fl[v])
    subsd xmm0, xmm2             # u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v] - fl[v])
    
    movsd [rsp+152+rax], xmm0
    
    inc rcx
    jmp u_loop
    
u_loop_end:
    
    # Extract u values
    movsd xmm0, [rsp+152]   # u[0]
    movsd xmm1, [rsp+160]   # u[1]
    movsd xmm2, [rsp+168]   # u[2]
    movsd xmm3, [rsp+176]   # u[3]
    movsd xmm4, [rsp+184]   # u[4]
    
    # rho = max(u[0], smalldens)
    movsd xmm9, [rsp+40]
    comisd xmm0, xmm9
    ja rho_keep
    movsd xmm0, xmm9
rho_keep:
    
    # Compute velocities and energy by dividing by rho
    movsd xmm10, xmm0       # rho
    divsd xmm1, xmm10       # vx = u[1]/rho
    divsd xmm2, xmm10       # vy = u[2]/rho
    divsd xmm3, xmm10       # vz = u[3]/rho
    divsd xmm4, xmm10       # e = u[4]/rho
    
    # e = max(e, smalle)
    movsd xmm9, [rsp+48]
    comisd xmm4, xmm9
    ja e_keep
    movsd xmm4, xmm9
e_keep:
    
    # Compute kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd xmm10, xmm1
    mulsd xmm10, xmm1       # vx^2
    movsd xmm11, xmm2
    mulsd xmm11, xmm2       # vy^2
    addsd xmm10, xmm11
    movsd xmm11, xmm3
    mulsd xmm11, xmm3       # vz^2
    addsd xmm10, xmm11      # vx^2 + vy^2 + vz^2
    
    movsd xmm11, [rsp+64]   # 0.5
    mulsd xmm10, xmm11      # kinetic energy = 0.5*(...)
    
    # ei = e - kinetic_energy
    movsd xmm11, xmm4
    subsd xmm11, xmm10
    
    # ei = max(ei, smalle)
    movsd xmm10, [rsp+48]
    comisd xmm11, xmm10
    ja ei_keep
    movsd xmm11, xmm10
ei_keep:
    
    # Store results back to s[6*i]
    movsd [r9], xmm0        # s[DENS] = rho
    movsd [r9+8], xmm1      # s[VELX] = vx
    movsd [r9+16], xmm2     # s[VELY] = vy
    movsd [r9+24], xmm3     # s[VELZ] = vz
    movsd [r9+32], xmm4     # s[ENER] = e
    movsd [r9+40], xmm11    # s[EINT] = ei
    
    inc rbx
    jmp main_loop
    
loop_exit:
    add rsp, 192
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
