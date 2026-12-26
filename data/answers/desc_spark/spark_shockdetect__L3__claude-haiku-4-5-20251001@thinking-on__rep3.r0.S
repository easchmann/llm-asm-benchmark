.section .rodata
.align 8
.abs_sign_mask:
    .quad 0x7fffffffffffffff
.five:
    .quad 0x4014000000000000

.section .text
.globl spark_shockdetect
.align 16
spark_shockdetect:
    # Arguments: rdi=n, rsi=q, xmm0=tiny, rdx=shock
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $64, %rsp
    
    mov %rdi, %r12              # r12 = n
    test %r12, %r12
    jle .Lexit
    
    movsd %xmm0, -8(%rbp)       # Save tiny
    
    xor %r10, %r10              # i = 0
    
.Lloop:
    cmp %r12, %r10
    jge .Lexit
    
    # Calculate offsets for cells i-1, i, i+1 (56 bytes = 7 doubles per cell)
    mov %r10, %r8
    imul $56, %r8               # r8 = 56*i (cell i-1 base)
    mov %r8, %r9
    add $56, %r9                # r9 = 56*i + 56 (cell i base)
    mov %r9, %r11
    add $56, %r11               # r11 = 56*i + 112 (cell i+1 base)
    
    # Load pressures (offset 32 = 4*8)
    movsd 32(%rsi,%r8), %xmm1   # P[i-1]
    movsd 32(%rsi,%r9), %xmm2   # P[i]
    movsd 32(%rsi,%r11), %xmm3  # P[i+1]
    
    # Load densities (offset 0)
    movsd (%rsi,%r8), %xmm4     # rho[i-1]
    movsd (%rsi,%r9), %xmm5     # rho[i]
    movsd (%rsi,%r11), %xmm6    # rho[i+1]
    
    # Load gamma (offset 40 = 5*8)
    movsd 40(%rsi,%r8), %xmm7   # gamma[i-1]
    movsd 40(%rsi,%r9), %xmm8   # gamma[i]
    movsd 40(%rsi,%r11), %xmm9  # gamma[i+1]
    
    # Load velocities (offset 8 = 1*8)
    movsd 8(%rsi,%r8), %xmm10   # u[i-1]
    movsd 8(%rsi,%r11), %xmm11  # u[i+1]
    
    movsd -8(%rbp), %xmm0       # Load tiny
    
    # Condition 1: |P[i+1] - P[i-1]| >= min(P[i-1], P[i], P[i+1])
    
    movsd %xmm3, %xmm12
    subsd %xmm1, %xmm12         # xmm12 = P[i+1] - P[i-1]
    
    # Compute absolute value
    movapd %xmm12, %xmm13
    andpd .abs_sign_mask(%rip), %xmm13  # xmm13 = |P[i+1] - P[i-1]|
    
    # Compute min(P[i-1], P[i], P[i+1])
    movsd %xmm1, %xmm14         # min = P[i-1]
    comisd %xmm2, %xmm14        # Compare with P[i]
    jle .Lmin_p1
    movsd %xmm2, %xmm14
.Lmin_p1:
    comisd %xmm3, %xmm14        # Compare with P[i+1]
    jle .Lmin_p2
    movsd %xmm3, %xmm14
.Lmin_p2:
    
    # Check: |dP| >= min_P?
    comisd %xmm14, %xmm13
    jb .Lcond_false             # If |dP| < min_P, condition 1 false
    
    # Condition 1 TRUE, check condition 2
    
    # Compute sound speeds: ss = sqrt(gamma * P / max(rho, tiny))
    
    # For cell i-1:
    movsd %xmm4, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss1_ok
    movsd %xmm0, %xmm13
.Lss1_ok:
    movsd %xmm7, %xmm15
    mulsd %xmm1, %xmm15         # gamma * P
    divsd %xmm13, %xmm15        # / max(rho, tiny)
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -16(%rbp)
    
    # For cell i:
    movsd %xmm5, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss2_ok
    movsd %xmm0, %xmm13
.Lss2_ok:
    movsd %xmm8, %xmm15
    mulsd %xmm2, %xmm15
    divsd %xmm13, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -24(%rbp)
    
    # For cell i+1:
    movsd %xmm6, %xmm13
    comisd %xmm0, %xmm13
    jg .Lss3_ok
    movsd %xmm0, %xmm13
.Lss3_ok:
    movsd %xmm9, %xmm15
    mulsd %xmm3, %xmm15
    divsd %xmm13, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -32(%rbp)
    
    # Find min sound speed
    movsd -16(%rbp), %xmm14
    movsd -24(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jle .Lmin_ss1
    movsd %xmm15, %xmm14
.Lmin_ss1:
    movsd -32(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jle .Lmin_ss2
    movsd %xmm15, %xmm14
.Lmin_ss2:
    
    # Compute velocity difference
    movsd %xmm11, %xmm12
    subsd %xmm10, %xmm12        # u[i+1] - u[i-1]
    
    # Compute -0.2 * min_ss = -min_ss / 5
    pxor %xmm13, %xmm13
    subsd %xmm14, %xmm13        # -min_ss
    divsd .five(%rip), %xmm13   # / 5 gives -0.2 * min_ss
    
    # Check: vel_diff <= -0.2 * min_ss?
    comisd %xmm13, %xmm12
    ja .Lcond_false             # If vel_diff > threshold, condition false
    
    # BOTH CONDITIONS TRUE
    mov $1, %rax
    mov %rax, (%rdx,%r10,8)     # shock[i] = 1
    jmp .Lnext
    
.Lcond_false:
    mov $0, %rax
    mov %rax, (%rdx,%r10,8)     # shock[i] = 0
    
.Lnext:
    inc %r10
    jmp .Lloop
    
.Lexit:
    add $64, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret
