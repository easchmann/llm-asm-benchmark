.intel_syntax noprefix
.globl spark_rkupdate

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux, 
#                      double dt, double dx, double c1, double c2, double c3, 
#                      double smalldens, double smalle)
#
# rdi = n
# rsi = s0
# rdx = s
# rcx = flux
# xmm0 = dt
# xmm1 = dx
# xmm2 = c1
# xmm3 = c2
# xmm4 = c3
# xmm5 = smalldens
# xmm6 = smalle

spark_rkupdate:
    push rbp
    mov rbp, rsp
    sub rsp, 256        # local variables and stack alignment
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    mov r8, rdi         # r8 = n
    mov r9, rsi         # r9 = s0
    mov r10, rdx        # r10 = s
    mov r11, rcx        # r11 = flux
    
    # Compute r = dt / dx
    divsd xmm0, xmm1    # xmm0 = dt / dx = r
    
    # Store coefficients in memory for easier access
    movsd [rsp + 0], xmm2    # c1
    movsd [rsp + 8], xmm3    # c2
    movsd [rsp + 16], xmm4   # c3
    movsd [rsp + 24], xmm0   # r
    movsd [rsp + 32], xmm5   # smalldens
    movsd [rsp + 40], xmm6   # smalle
    
    xor r12, r12        # i = 0
    
.loop_i:
    cmp r12, r8         # if i >= n
    jge .done
    
    # a = s0 + 6*i, b = s + 6*i, fl = flux + 5*i, fr = flux + 5*(i+1)
    mov rax, r12
    imul rax, 6
    mov rbx, r12
    imul rbx, 5
    
    mov r13, r9         # r13 = s0 base
    add r13, rax        # r13 = a = s0 + 6*i
    
    mov r14, r10        # r14 = s base
    add r14, rax        # r14 = b = s + 6*i
    
    mov r15, r11        # r15 = flux base
    add r15, rbx        # r15 = fl = flux + 5*i
    
    # Compute u0[5] = {a[0], a[0]*a[1], a[0]*a[2], a[0]*a[3], a[0]*a[4]}
    movsd xmm7, [r13]           # xmm7 = a[DENS]
    movsd xmm8, [r13 + 8]       # xmm8 = a[VELX]
    movsd xmm9, [r13 + 16]      # xmm9 = a[VELY]
    movsd xmm10, [r13 + 24]     # xmm10 = a[VELZ]
    movsd xmm11, [r13 + 32]     # xmm11 = a[ENER]
    
    # u0[0] = a[DENS]
    movsd [rsp + 48], xmm7
    
    # u0[1] = a[DENS] * a[VELX]
    movsd xmm12, xmm7
    mulsd xmm12, xmm8
    movsd [rsp + 56], xmm12
    
    # u0[2] = a[DENS] * a[VELY]
    movsd xmm12, xmm7
    mulsd xmm12, xmm9
    movsd [rsp + 64], xmm12
    
    # u0[3] = a[DENS] * a[VELZ]
    movsd xmm12, xmm7
    mulsd xmm12, xmm10
    movsd [rsp + 72], xmm12
    
    # u0[4] = a[DENS] * a[ENER]
    movsd xmm12, xmm7
    mulsd xmm12, xmm11
    movsd [rsp + 80], xmm12
    
    # Compute us[5] = {b[0], b[0]*b[1], b[0]*b[2], b[0]*b[3], b[0]*b[4]}
    movsd xmm7, [r14]           # xmm7 = b[DENS]
    movsd xmm8, [r14 + 8]       # xmm8 = b[VELX]
    movsd xmm9, [r14 + 16]      # xmm9 = b[VELY]
    movsd xmm10, [r14 + 24]     # xmm10 = b[VELZ]
    movsd xmm11, [r14 + 32]     # xmm11 = b[ENER]
    
    # us[0] = b[DENS]
    movsd [rsp + 88], xmm7
    
    # us[1] = b[DENS] * b[VELX]
    movsd xmm12, xmm7
    mulsd xmm12, xmm8
    movsd [rsp + 96], xmm12
    
    # us[2] = b[DENS] * b[VELY]
    movsd xmm12, xmm7
    mulsd xmm12, xmm9
    movsd [rsp + 104], xmm12
    
    # us[3] = b[DENS] * b[VELZ]
    movsd xmm12, xmm7
    mulsd xmm12, xmm10
    movsd [rsp + 112], xmm12
    
    # us[4] = b[DENS] * b[ENER]
    movsd xmm12, xmm7
    mulsd xmm12, xmm11
    movsd [rsp + 120], xmm12
    
    # Load coefficients
    movsd xmm6, [rsp]        # xmm6 = c1
    movsd xmm7, [rsp + 8]    # xmm7 = c2
    movsd xmm8, [rsp + 16]   # xmm8 = c3
    movsd xmm13, [rsp + 24]  # xmm13 = r
    
    # Compute u[v] for v = 0..4
    xor ecx, ecx        # v = 0
    
.loop_v:
    cmp ecx, 5
    jge .end_loop_v
    
    # Get fl[v] and fr[v]
    mov rax, r15
    add rax, rcx
    imul rax, 8
    movsd xmm9, [r11 + rax]     # fl[v]
    
    mov rax, r15
    add rax, 5
    add rax, rcx
    imul rax, 8
    movsd xmm10, [r11 + rax]    # fr[v]
    
    # Compute r * (fr[v] - fl[v])
    subsd xmm10, xmm9
    mulsd xmm10, xmm13
    
    # Load u0[v], us[v]
    mov rax, rcx
    imul rax, 8
    movsd xmm11, [rsp + 48 + rax]   # u0[v]
    movsd xmm12, [rsp + 88 + rax]   # us[v]
    
    # u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    movsd xmm9, xmm6
    mulsd xmm9, xmm11       # c1 * u0[v]
    
    movsd xmm14, xmm7
    mulsd xmm14, xmm12      # c2 * us[v]
    addsd xmm9, xmm14
    
    xorpd xmm14, xmm14
    subsd xmm14, xmm10      # -(r * (fr[v] - fl[v]))
    mulsd xmm14, xmm8       # c3 * -(r * (fr[v] - fl[v]))
    addsd xmm9, xmm14
    
    # Store u[v]
    mov rax, rcx
    imul rax, 8
    movsd [rsp + 128 + rax], xmm9
    
    inc ecx
    jmp .loop_v
    
.end_loop_v:
    
    # Load u[0] and smalldens
    movsd xmm9, [rsp + 128]      # u[0]
    movsd xmm10, [rsp + 32]      # smalldens
    
    # rho = u[0] > smalldens ? u[0] : smalldens
    comisd xmm9, xmm10
    cmovbe rax, rax
    jae .rho_is_u0
    movsd xmm9, xmm10
.rho_is_u0:
    movsd [rsp + 168], xmm9      # Store rho
    
    # Load u[1], u[2], u[3], u[4]
    movsd xmm11, [rsp + 136]     # u[1]
    movsd xmm12, [rsp + 144]     # u[2]
    movsd xmm13, [rsp + 152]     # u[3]
    movsd xmm14, [rsp + 160]     # u[4]
    
    # Compute velocities: vx, vy, vz
    divsd xmm11, xmm9           # vx = u[1] / rho
    divsd xmm12, xmm9           # vy = u[2] / rho
    divsd xmm13, xmm9           # vz = u[3] / rho
    
    movsd [rsp + 176], xmm11    # Store vx
    movsd [rsp + 184], xmm12    # Store vy
    movsd [rsp + 192], xmm13    # Store vz
    
    # Compute e
    divsd xmm14, xmm9           # e = u[4] / rho
    
    # e = smalle > e ? smalle : e
    movsd xmm15, [rsp + 40]     # xmm15 = smalle
    comisd xmm15, xmm14
    ja .e_is_smalle
    movsd xmm14, xmm14          # e stays as is
    jmp .e_done
.e_is_smalle:
    movsd xmm14, xmm15
.e_done:
    movsd [rsp + 200], xmm14    # Store e
    
    # Compute ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
    movsd xmm11, [rsp + 176]    # vx
    movsd xmm12, [rsp + 184]    # vy
    movsd xmm13, [rsp + 192]    # vz
    
    mulsd xmm11, xmm11         # vx*vx
    mulsd xmm12, xmm12         # vy*vy
    mulsd xmm13, xmm13         # vz*vz
    
    addsd xmm11, xmm12
    addsd xmm11, xmm13
    
    movsd xmm12, [rsp + 0]      # Load 1.0 coefficient as divisor
    pxor xmm12, xmm12
    mov rax, 0x3fe0000000000000 # 0.5 in double
    movq xmm12, rax
    
    mulsd xmm11, xmm12         # 0.5 * (vx*vx + vy*vy + vz*vz)
    
    movsd xmm14, [rsp + 200]    # e
    subsd xmm14, xmm11         # ei = e - 0.5*...
    
    # ei = smalle > ei ? smalle : ei
    comisd xmm15, xmm14
    ja .ei_is_smalle
    movsd xmm14, xmm14          # ei stays as is
    jmp .ei_done
.ei_is_smalle:
    movsd xmm14, xmm15
.ei_done:
    
    # Store results in s
    movsd xmm9, [rsp + 168]     # rho
    movsd xmm11, [rsp + 176]    # vx
    movsd xmm12, [rsp + 184]    # vy
    movsd xmm13, [rsp + 192]    # vz
    movsd xmm10, [rsp + 200]    # e
    
    movsd [r14], xmm9           # b[DENS] = rho
    movsd [r14 + 8], xmm11      # b[VELX] = vx
    movsd [r14 + 16], xmm12     # b[VELY] = vy
    movsd [r14 + 24], xmm13     # b[VELZ] = vz
    movsd [r14 + 32], xmm10     # b[ENER] = e
    movsd [r14 + 40], xmm14     # b[EINT] = ei
    
    inc r12
    jmp .loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret
