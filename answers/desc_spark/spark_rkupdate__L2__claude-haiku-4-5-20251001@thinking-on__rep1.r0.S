.text
.globl spark_rkupdate

spark_rkupdate:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # Stack: c3, smalldens, smalle
    
    push rbp
    mov rbp, rsp
    sub rsp, 0x80
    
    # Load stack arguments into registers/XMM
    movsd xmm4, [rbp+16]    # c3
    movsd xmm5, [rbp+24]    # smalldens
    movsd xmm6, [rbp+32]    # smalle
    
    # Precompute theta = c3 * dt
    movsd xmm7, xmm0
    mulsd xmm7, xmm4        # xmm7 = theta
    
    # Precompute 1/dx
    movsd xmm8, [.const_one]
    divsd xmm8, xmm1        # xmm8 = 1/dx
    
    xor r8, r8              # i = 0
    
.loop_i:
    cmp r8, rdi
    jge .done
    
    # Compute array offsets
    mov r9, r8
    imul r9, 48             # r9 = i * 6 * 8 (offset in s0/s)
    mov r10, r8
    imul r10, 40            # r10 = i * 5 * 8 (offset in flux face i)
    mov r11, r10
    add r11, 40             # r11 = (i+1) * 5 * 8 (offset in flux face i+1)
    
    # Load s0[6*i + ...]
    movsd xmm9, [rsi+r9]    # rho^0
    movsd xmm10, [rsi+r9+8] # vx^0
    movsd xmm11, [rsi+r9+16] # vy^0
    movsd xmm12, [rsi+r9+24] # vz^0
    movsd xmm13, [rsi+r9+32] # q^0
    
    # Form U^0: conservative variables
    # rho^0 stays as is
    # (rho*u)^0 = rho * u
    # E^0 = rho * q
    movapd xmm14, xmm9
    mulsd xmm10, xmm9       # rho*vx
    mulsd xmm11, xmm9       # rho*vy
    mulsd xmm12, xmm9       # rho*vz
    movapd xmm15, xmm13
    mulsd xmm15, xmm9       # E^0 = q * rho
    
    # Save U^0 on stack
    movsd [rbp-8], xmm14    # rho^0
    movsd [rbp-16], xmm10   # (rho*u_x)^0
    movsd [rbp-24], xmm11   # (rho*u_y)^0
    movsd [rbp-32], xmm12   # (rho*u_z)^0
    movsd [rbp-40], xmm15   # E^0
    
    # Load s[6*i + ...]
    movsd xmm9, [rdx+r9]
    movsd xmm10, [rdx+r9+8]
    movsd xmm11, [rdx+r9+16]
    movsd xmm12, [rdx+r9+24]
    movsd xmm13, [rdx+r9+32]
    
    # Form U^s
    movapd xmm14, xmm9
    mulsd xmm10, xmm9
    mulsd xmm11, xmm9
    mulsd xmm12, xmm9
    movapd xmm15, xmm13
    mulsd xmm15, xmm9
    
    # Save U^s on stack
    movsd [rbp-48], xmm14   # rho^s
    movsd [rbp-56], xmm10   # (rho*u_x)^s
    movsd [rbp-64], xmm11   # (rho*u_y)^s
    movsd [rbp-72], xmm12   # (rho*u_z)^s
    movsd [rbp-80], xmm15   # E^s
    
    # Load flux^- (face i)
    movsd xmm9, [rcx+r10]       # mass
    movsd xmm10, [rcx+r10+8]    # x-mom
    movsd xmm11, [rcx+r10+16]   # y-mom
    movsd xmm12, [rcx+r10+24]   # z-mom
    movsd xmm13, [rcx+r10+32]   # energy
    
    # Load flux^+ (face i+1)
    movsd xmm14, [rcx+r11]      # mass
    movsd xmm15, [rcx+r11+8]    # x-mom (temp in xmm15)
    movsd [rbp-88], xmm15
    movsd xmm15, [rcx+r11+16]   # y-mom
    movsd [rbp-96], xmm15
    movsd xmm15, [rcx+r11+24]   # z-mom
    movsd [rbp-104], xmm15
    movsd xmm15, [rcx+r11+32]   # energy
    movsd [rbp-112], xmm15
    
    # Compute: U = a*U^0 + b*U^s - theta*DF
    # where DF = (F^+ - F^-) / dx
    
    # Component 0: rho
    movsd xmm9, [rbp-8]     # rho^0
    mulsd xmm9, xmm2        # a * rho^0
    movsd xmm10, [rbp-48]   # rho^s
    mulsd xmm10, xmm3       # b * rho^s
    addsd xmm9, xmm10       # a*rho^0 + b*rho^s
    
    movsd xmm10, [rcx+r11]  # F^+[0]
    subsd xmm10, [rcx+r10]  # F^+[0] - F^-[0]
    mulsd xmm10, xmm8       # (F^+[0] - F^-[0]) / dx
    mulsd xmm10, xmm7       # theta * DF[0]
    subsd xmm9, xmm10       # U[0] = a*U0 + b*Us - theta*DF
    movsd [rbp-120], xmm9   # rho~
    
    # Component 1: rho*u_x
    movsd xmm9, [rbp-16]    # (rho*u_x)^0
    mulsd xmm9, xmm2
    movsd xmm10, [rbp-56]   # (rho*u_x)^s
    mulsd xmm10, xmm3
    addsd xmm9, xmm10
    
    movsd xmm10, [rbp-88]   # F^+[1]
    subsd xmm10, [rcx+r10+8] # F^+[1] - F^-[1]
    mulsd xmm10, xmm8
    mulsd xmm10, xmm7
    subsd xmm9, xmm10
    movsd [rbp-128], xmm9   # m_x~
    
    # Component 2: rho*u_y
    movsd xmm9, [rbp-24]
    mulsd xmm9, xmm2
    movsd xmm10, [rbp-64]
    mulsd xmm10, xmm3
    addsd xmm9, xmm10
    
    movsd xmm10, [rbp-96]
    subsd xmm10, [rcx+r10+16]
    mulsd xmm10, xmm8
    mulsd xmm10, xmm7
    subsd xmm9, xmm10
    movsd [rbp-136], xmm9   # m_y~
    
    # Component 3: rho*u_z
    movsd xmm9, [rbp-32]
    mulsd xmm9, xmm2
    movsd xmm10, [rbp-72]
    mulsd xmm10, xmm3
    addsd xmm9, xmm10
    
    movsd xmm10, [rbp-104]
    subsd xmm10, [rcx+r10+24]
    mulsd xmm10, xmm8
    mulsd xmm10, xmm7
    subsd xmm9, xmm10
    movsd [rbp-144], xmm9   # m_z~
    
    # Component 4: E
    movsd xmm9, [rbp-40]
    mulsd xmm9, xmm2
    movsd xmm10, [rbp-80]
    mulsd xmm10, xmm3
    addsd xmm9, xmm10
    
    movsd xmm10, [rbp-112]
    subsd xmm10, [rcx+r10+32]
    mulsd xmm10, xmm8
    mulsd xmm10, xmm7
    subsd xmm9, xmm10
    movsd [rbp-152], xmm9   # E~
    
    # Extract primitives from U~
    movsd xmm9, [rbp-120]   # rho~
    movsd xmm10, [rbp-128]  # m_x~
    movsd xmm11, [rbp-136]  # m_y~
    movsd xmm12, [rbp-144]  # m_z~
    movsd xmm13, [rbp-152]  # E~
    
    # rho+ = max(rho~, smalldens)
    maxsd xmm9, xmm5        # rho+ = max(rho~, smalldens)
    movsd [rbp-160], xmm9   # save rho+
    
    # u+ = m~ / rho+
    movsd xmm14, xmm10
    divsd xmm14, xmm9       # u+_x = m_x~ / rho+
    movsd xmm15, xmm11
    divsd xmm15, xmm9       # u+_y = m_y~ / rho+
    movsd [rbp-168], xmm15  # save u+_y
    
    movsd xmm15, xmm12
    divsd xmm15, xmm9       # u+_z = m_z~ / rho+
    movsd [rbp-176], xmm15  # save u+_z
    
    # q+ = max(smalle, E~ / rho+)
    movsd xmm15, xmm13
    divsd xmm15, xmm9
    maxsd xmm15, xmm6       # q+ = max(smalle, E~ / rho+)
    movsd [rbp-184], xmm15  # save q+
    
    # k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
    movsd xmm10, xmm14      # u+_x
    mulsd xmm10, xmm10
    movsd xmm11, [rbp-168]  # u+_y
    mulsd xmm11, xmm11
    addsd xmm10, xmm11
    movsd xmm11, [rbp-176]  # u+_z
    mulsd xmm11, xmm11
    addsd xmm10, xmm11
    mulsd xmm10, [.const_half]  # 0.5
    
    # e+ = max(smalle, q+ - k+)
    movsd xmm11, [rbp-184]  # q+
    subsd xmm11, xmm10      # q+ - k+
    maxsd xmm11, xmm6       # e+ = max(smalle, q+ - k+)
    
    # Store updated cell: s[6*i + ...] = (rho+, u+_x, u+_y, u+_z, q+, e+)
    movsd [rdx+r9], xmm9    # rho+
    movsd [rdx+r9+8], xmm14 # u+_x
    movsd [rdx+r9+16], [rbp-168]  # u+_y
    movsd xmm15, [rbp-176]
    movsd [rdx+r9+24], xmm15 # u+_z
    movsd xmm15, [rbp-184]
    movsd [rdx+r9+32], xmm15 # q+
    movsd [rdx+r9+40], xmm11 # e+
    
    inc r8
    jmp .loop_i
    
.done:
    add rsp, 0x80
    pop rbp
    ret

.data
.align 8
.const_one:
    .double 1.0
.const_half:
    .double 0.5
