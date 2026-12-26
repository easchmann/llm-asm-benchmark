.section .rodata
.align 8
one_const: .double 1.0
half_const: .double 0.5

.section .text
.globl spark_rkupdate
.align 16

spark_rkupdate:
    # Arguments (System V AMD64):
    # edi = n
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
    
    push rbp
    mov rbp, rsp
    sub rsp, 160
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12d, edi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    
    # Save FP arguments to stack
    movsd [rsp+0], xmm0   # dt
    movsd [rsp+8], xmm1   # dx
    movsd [rsp+16], xmm2  # c1
    movsd [rsp+24], xmm3  # c2
    movsd [rsp+32], xmm4  # c3
    movsd [rsp+40], xmm5  # smalldens
    movsd [rsp+48], xmm6  # smalle
    
    # Precompute theta = c3 * dt
    mulsd xmm4, xmm0
    movsd [rsp+56], xmm4
    
    # Precompute 1/dx
    movsd xmm7, [rip + one_const]
    movsd xmm8, [rsp+8]
    divsd xmm7, xmm8
    movsd [rsp+64], xmm7
    
    xor ebx, ebx
    
.loop:
    cmp ebx, r12d
    jge .exit
    
    # Calculate offsets: s0[6*i] and s[6*i] use 48*i bytes
    # flux[5*i] uses 40*i bytes
    lea r8, [rbx*48]
    lea r9, [rbx*40]
    lea r10, [r9 + 40]
    
    # === Load and compute U^0 = (rho^0, rho^0*vx^0, rho^0*vy^0, rho^0*vz^0, rho^0*q^0) ===
    movsd xmm0, [r13 + r8]
    movsd xmm7, xmm0
    movsd [rsp+72], xmm0
    
    movsd xmm1, [r13 + r8 + 8]
    mulsd xmm1, xmm7
    movsd [rsp+80], xmm1
    
    movsd xmm1, [r13 + r8 + 16]
    mulsd xmm1, xmm7
    movsd [rsp+88], xmm1
    
    movsd xmm1, [r13 + r8 + 24]
    mulsd xmm1, xmm7
    movsd [rsp+96], xmm1
    
    movsd xmm1, [r13 + r8 + 32]
    mulsd xmm1, xmm7
    movsd [rsp+104], xmm1
    
    # === Load and compute U^s ===
    movsd xmm0, [r14 + r8]
    movsd xmm7, xmm0
    movsd [rsp+112], xmm0
    
    movsd xmm1, [r14 + r8 + 8]
    mulsd xmm1, xmm7
    movsd [rsp+120], xmm1
    
    movsd xmm1, [r14 + r8 + 16]
    mulsd xmm1, xmm7
    movsd [rsp+128], xmm1
    
    movsd xmm1, [r14 + r8 + 24]
    mulsd xmm1, xmm7
    movsd [rsp+136], xmm1
    
    movsd xmm1, [r14 + r8 + 32]
    mulsd xmm1, xmm7
    movsd [rsp+144], xmm1
    
    # === Compute U = c1*U^0 + c2*U^s - theta*DF for each component ===
    movsd xmm0, [rsp+16]  # c1
    movsd xmm1, [rsp+24]  # c2
    movsd xmm2, [rsp+56]  # theta
    movsd xmm7, [rsp+64]  # 1/dx
    
    # U[0]
    movsd xmm3, [r15 + r10]
    subsd xmm3, [r15 + r9]
    mulsd xmm3, xmm7
    movsd xmm4, xmm0
    mulsd xmm4, [rsp+72]
    movsd xmm5, xmm1
    mulsd xmm5, [rsp+112]
    addsd xmm4, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    subsd xmm4, xmm5
    movsd [rsp+72], xmm4
    
    # U[1]
    movsd xmm3, [r15 + r10 + 8]
    subsd xmm3, [r15 + r9 + 8]
    mulsd xmm3, xmm7
    movsd xmm4, xmm0
    mulsd xmm4, [rsp+80]
    movsd xmm5, xmm1
    mulsd xmm5, [rsp+120]
    addsd xmm4, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    subsd xmm4, xmm5
    movsd [rsp+80], xmm4
    
    # U[2]
    movsd xmm3, [r15 + r10 + 16]
    subsd xmm3, [r15 + r9 + 16]
    mulsd xmm3, xmm7
    movsd xmm4, xmm0
    mulsd xmm4, [rsp+88]
    movsd xmm5, xmm1
    mulsd xmm5, [rsp+128]
    addsd xmm4, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    subsd xmm4, xmm5
    movsd [rsp+88], xmm4
    
    # U[3]
    movsd xmm3, [r15 + r10 + 24]
    subsd xmm3, [r15 + r9 + 24]
    mulsd xmm3, xmm7
    movsd xmm4, xmm0
    mulsd xmm4, [rsp+96]
    movsd xmm5, xmm1
    mulsd xmm5, [rsp+136]
    addsd xmm4, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    subsd xmm4, xmm5
    movsd [rsp+96], xmm4
    
    # U[4]
    movsd xmm3, [r15 + r10 + 32]
    subsd xmm3, [r15 + r9 + 32]
    mulsd xmm3, xmm7
    movsd xmm4, xmm0
    mulsd xmm4, [rsp+104]
    movsd xmm5, xmm1
    mulsd xmm5, [rsp+144]
    addsd xmm4, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, xmm3
    subsd xmm4, xmm5
    movsd [rsp+104], xmm4
    
    # === Extract and update state ===
    movsd xmm0, [rsp+72]   # rho~
    movsd xmm1, [rsp+80]   # m~_x
    movsd xmm2, [rsp+88]   # m~_y
    movsd xmm3, [rsp+96]   # m~_z
    movsd xmm4, [rsp+104]  # E~
    
    # rho+ = max(rho~, smalldens)
    movsd xmm5, [rsp+40]
    maxsd xmm0, xmm5
    
    # u+ = m~ / rho+
    divsd xmm1, xmm0
    divsd xmm2, xmm0
    divsd xmm3, xmm0
    
    # q+ = max(E~ / rho+, smalle)
    movsd xmm5, xmm4
    divsd xmm5, xmm0
    movsd xmm6, [rsp+48]
    maxsd xmm5, xmm6
    
    # k+ = 0.5 * |u+|^2
    movsd xmm7, xmm1
    mulsd xmm7, xmm1
    movsd xmm8, xmm2
    mulsd xmm8, xmm2
    addsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, xmm3
    addsd xmm7, xmm8
    movsd xmm8, [rip + half_const]
    mulsd xmm7, xmm8
    
    # e+ = max(q+ - k+, smalle)
    movsd xmm8, xmm5
    subsd xmm8, xmm7
    maxsd xmm8, xmm6
    
    # Store s[6*i:6*i+6] = (rho+, u+_x, u+_y, u+_z, q+, e+)
    movsd [r14 + r8], xmm0
    movsd [r14 + r8 + 8], xmm1
    movsd [r14 + r8 + 16], xmm2
    movsd [r14 + r8 + 24], xmm3
    movsd [r14 + r8 + 32], xmm5
    movsd [r14 + r8 + 40], xmm8
    
    inc ebx
    jmp .loop
    
.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 160
    pop rbp
    ret
