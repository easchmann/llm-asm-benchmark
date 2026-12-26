.section .text
.globl spark_rkupdate

spark_rkupdate:
    # Parameters:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 160
    
    # Stack layout (offsets from rsp):
    # [rsp + 0]: r
    # [rsp + 8]: c1
    # [rsp + 16]: c2
    # [rsp + 24]: c3
    # [rsp + 32]: smalldens
    # [rsp + 40]: smalle
    # [rsp + 48..87]: u[5]
    # [rsp + 88..95]: vx
    # [rsp + 96..103]: vy
    # [rsp + 104..111]: vz
    # [rsp + 112..119]: e
    # [rsp + 120..127]: ei
    
    # Compute r = dt / dx
    divsd xmm0, xmm1
    
    # Save parameters on stack
    movsd [rsp], xmm0       # r
    movsd 8[rsp], xmm2      # c1
    movsd 16[rsp], xmm3     # c2
    movsd 24[rsp], xmm4     # c3
    movsd 32[rsp], xmm5     # smalldens
    movsd 40[rsp], xmm6     # smalle
    
    xor r8d, r8d            # i = 0
    
.loop_i:
    cmp r8d, edi            # i < n?
    jge .loop_i_end
    
    # Compute pointers
    mov r9, r8
    lea r9, [r9 + r9*2]     # r9 = 3*i
    shl r9, 4               # r9 = 48*i (bytes for 6 doubles)
    
    lea r10, [rsi + r9]     # r10 = a = s0[6*i]
    lea r11, [rdx + r9]     # r11 = b = s[6*i]
    
    mov r12, r8
    lea r12, [r12 + r12*4]  # r12 = 5*i
    shl r12, 3              # r12 = 40*i (bytes for 5 doubles)
    
    lea r13, [rcx + r12]    # r13 = fl = flux[5*i]
    lea r14, [rcx + r12 + 40] # r14 = fr = flux[5*(i+1)]
    
    # Load computation parameters
    movsd xmm7, [rsp]       # r
    movsd xmm2, 8[rsp]      # c1
    movsd xmm3, 16[rsp]     # c2
    movsd xmm4, 24[rsp]     # c3
    
    # Compute u[v] for v = 0..4
    xor ebx, ebx            # v = 0
    
.loop_v:
    cmp ebx, 5
    jge .loop_v_end
    
    mov eax, ebx
    shl eax, 3              # offset = 8*v
    
    # Compute u0[v] = a[0] * (a[v] if v>0 else 1)
    movsd xmm0, [r10]       # a[0]
    test ebx, ebx
    jz .u0_v_is_0
    
    movsd xmm1, [r10 + rax]
    mulsd xmm0, xmm1        # u0[v] = a[0] * a[v]
    
.u0_v_is_0:
    # xmm0 = u0[v]
    
    # Compute us[v] = b[0] * (b[v] if v>0 else 1)
    movsd xmm1, [r11]       # b[0]
    test ebx, ebx
    jz .us_v_is_0
    
    movsd xmm8, [r11 + rax]
    movsd xmm5, xmm1
    mulsd xmm5, xmm8        # us[v] = b[0] * b[v]
    jmp .us_v_done
    
.us_v_is_0:
    movsd xmm5, xmm1        # us[v] = b[0]
    
.us_v_done:
    # Compute flux difference
    movsd xmm9, [r14 + rax] # fr[v]
    movsd xmm10, [r13 + rax] # fl[v]
    subsd xmm9, xmm10       # fr[v] - fl[v]
    
    # u[v] = c1*u0[v] + c2*us[v] + c3*(-(r*(fr[v]-fl[v])))
    movsd xmm6, xmm0
    mulsd xmm6, xmm2        # c1 * u0[v]
    
    movsd xmm8, xmm5
    mulsd xmm8, xmm3        # c2 * us[v]
    addsd xmm6, xmm8
    
    movsd xmm8, xmm9
    mulsd xmm8, xmm7        # r * (fr[v] - fl[v])
    negsd xmm8              # -(r * (fr[v] - fl[v]))
    mulsd xmm8, xmm4        # c3 * (...)
    addsd xmm6, xmm8
    
    # Save u[v]
    movsd 48[rsp + rax], xmm6
    
    inc ebx
    jmp .loop_v
    
.loop_v_end:
    
    # Process final cell values
    
    # rho = (u[0] > smalldens) ? u[0] : smalldens
    movsd xmm0, 48[rsp]     # u[0]
    movsd xmm1, 32[rsp]     # smalldens
    
    comisd xmm0, xmm1
    ja .rho_is_u0
    
    movsd xmm5, xmm1        # rho = smalldens
    jmp .rho_done
    
.rho_is_u0:
    movsd xmm5, xmm0        # rho = u[0]
    
.rho_done:
    
    # vx = u[1] / rho
    movsd xmm0, 56[rsp]     # u[1]
    divsd xmm0, xmm5
    movsd 88[rsp], xmm0
    
    # vy = u[2] / rho
    movsd xmm0, 64[rsp]     # u[2]
    divsd xmm0, xmm5
    movsd 96[rsp], xmm0
    
    # vz = u[3] / rho
    movsd xmm0, 72[rsp]     # u[3]
    divsd xmm0, xmm5
    movsd 104[rsp], xmm0
    
    # e = max(u[4] / rho, smalle)
    movsd xmm0, 80[rsp]     # u[4]
    divsd xmm0, xmm5
    movsd xmm1, 40[rsp]     # smalle
    
    comisd xmm0, xmm1
    ja .e_ok
    movsd xmm0, xmm1
    
.e_ok:
    movsd 112[rsp], xmm0
    
    # ei = e - 0.5 * (vx^2 + vy^2 + vz^2)
    movsd xmm0, 88[rsp]     # vx
    mulsd xmm0, xmm0
    
    movsd xmm1, 96[rsp]     # vy
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    movsd xmm1, 104[rsp]    # vz
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    movsd xmm1, [rel .half]
    mulsd xmm0, xmm1
    
    movsd xmm1, 112[rsp]    # e
    subsd xmm1, xmm0        # ei
    
    # ei = max(ei, smalle)
    movsd xmm0, 40[rsp]     # smalle
    comisd xmm1, xmm0
    ja .ei_ok
    movsd xmm1, xmm0
    
.ei_ok:
    
    # Store results: b[DENS..EINT] = rho, vx, vy, vz, e, ei
    movsd [r11], xmm5       # b[0] = rho
    
    movsd xmm0, 88[rsp]
    movsd 8[r11], xmm0      # b[1] = vx
    
    movsd xmm0, 96[rsp]
    movsd 16[r11], xmm0     # b[2] = vy
    
    movsd xmm0, 104[rsp]
    movsd 24[r11], xmm0     # b[3] = vz
    
    movsd xmm0, 112[rsp]
    movsd 32[r11], xmm0     # b[4] = e
    
    movsd 40[r11], xmm1     # b[5] = ei
    
    inc r8d
    jmp .loop_i
    
.loop_i_end:
    
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.half:
    .double 0.5
