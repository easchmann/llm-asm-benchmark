.section .rodata
.align 16
.abs_sign_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.five:
    .quad 0x4014000000000000
    .quad 0x4014000000000000

.section .text
.globl spark_shockdetect
.align 16
spark_shockdetect:
    # Arguments: %rdi=n, %rsi=q, %xmm0=tiny, %rdx=shock
    
    test %rdi, %rdi
    jle .Lexit
    
    xor %r10, %r10              # i = 0
    
.Lloop:
    cmp %rdi, %r10
    jge .Lexit
    
    # Calculate offsets for cells i-1, i, i+1
    mov %r10, %r8
    imul $56, %r8               # r8 = 56*i (cell i-1 offset)
    lea 56(%r8), %r9            # r9 = 56*i + 56 (cell i offset)
    lea 112(%r8), %r11          # r11 = 56*i + 112 (cell i+1 offset)
    
    # Load pressures (offset 32 = 4*8)
    movsd 32(%rsi,%r8), %xmm2   # P[i-1]
    movsd 32(%rsi,%r9), %xmm3   # P[i]
    movsd 32(%rsi,%r11), %xmm4  # P[i+1]
    
    # Load densities (offset 0)
    movsd (%rsi,%r8), %xmm5     # rho[i-1]
    movsd (%rsi,%r9), %xmm6     # rho[i]
    movsd (%rsi,%r11), %xmm7    # rho[i+1]
    
    # Load gamma (offset 40 = 5*8)
    movsd 40(%rsi,%r8), %xmm8   # gamma[i-1]
    movsd 40(%rsi,%r9), %xmm9   # gamma[i]
    movsd 40(%rsi,%r11), %xmm10 # gamma[i+1]
    
    # Load velocities (offset 8 = 1*8)
    movsd 8(%rsi,%r8), %xmm11   # u[i-1]
    movsd 8(%rsi,%r11), %xmm12  # u[i+1]
    
    # Condition 1: |P[i+1] - P[i-1]| >= min(P[i-1], P[i], P[i+1])
    
    movsd %xmm4, %xmm13
    subsd %xmm2, %xmm13         # P[i+1] - P[i-1]
    
    # Compute absolute value using mask
    movapd .abs_sign_mask(%rip), %xmm14
    andpd %xmm14, %xmm13        # |P[i+1] - P[i-1]|
    
    # Compute min(P[i-1], P[i], P[i+1])
    movsd %xmm2, %xmm14
    comisd %xmm3, %xmm14
    jle .Lmin_p1
    movsd %xmm3, %xmm14
.Lmin_p1:
    comisd %xmm4, %xmm14
    jle .Lmin_p2
    movsd %xmm4, %xmm14
.Lmin_p2:
    
    # Check condition 1: |dP| >= min_P
    comisd %xmm14, %xmm13
    jb .Lcond_false
    
    # Condition 1 TRUE, check condition 2
    
    # Compute sound speeds: ss = sqrt(gamma * P / max(rho, tiny))
    
    # For cell i-1:
    movsd %xmm5, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss1_ok
    movsd %xmm0, %xmm13
.Lss1_ok:
    movsd %xmm8, %xmm15
    mulsd %xmm2, %xmm15
    divsd %xmm13, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, %xmm2         # reuse xmm2
    
    # For cell i:
    movsd %xmm6, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss2_ok
    movsd %xmm0, %xmm13
.Lss2_ok:
    movsd %xmm9, %xmm15
    mulsd %xmm3, %xmm15
    divsd %xmm13, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, %xmm3         # reuse xmm3
    
    # For cell i+1:
    movsd %xmm7, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss3_ok
    movsd %xmm0, %xmm13
.Lss3_ok:
    movsd %xmm10, %xmm15
    mulsd %xmm4, %xmm15
    divsd %xmm13, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, %xmm4         # reuse xmm4
    
    # Find min sound speed
    comisd %xmm3, %xmm2
    jle .Lmin_ss1
    movsd %xmm3, %xmm2
.Lmin_ss1:
    comisd %xmm4, %xmm2
    jle .Lmin_ss2
    movsd %xmm4, %xmm2
.Lmin_ss2:
    
    # Compute velocity difference
    movsd %xmm12, %xmm13
    subsd %xmm11, %xmm13        # u[i+1] - u[i-1]
    
    # Compute threshold: -0.2 * min_ss = -min_ss / 5
    pxor %xmm14, %xmm14
    subsd %xmm2, %xmm14         # -min_ss
    divsd .five(%rip), %xmm14   # / 5 = -0.2 * min_ss
    
    # Check condition 2: vel_diff <= threshold
    comisd %xmm14, %xmm13
    ja .Lcond_false
    
    # BOTH CONDITIONS TRUE
    mov $1, %rax
    mov %rax, (%rdx,%r10,8)
    jmp .Lnext
    
.Lcond_false:
    mov $0, %rax
    mov %rax, (%rdx,%r10,8)
    
.Lnext:
    inc %r10
    jmp .Lloop
    
.Lexit:
    ret
