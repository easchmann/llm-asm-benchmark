.globl spark_shockdetect
.text
spark_shockdetect:
    # rdi = n
    # rsi = q (pointer to doubles)
    # xmm0 = tiny (double)
    # rdx = shock (pointer to longs)
    
    # Load constants into dedicated xmm registers
    movsd .const_0_5(%rip), %xmm11
    movsd .const_0_1(%rip), %xmm12
    movsd .const_2(%rip), %xmm13
    movsd .sign_bit(%rip), %xmm14
    
    xor %r8, %r8        # i = 0
    
.loop_i:
    cmp %rdi, %r8
    jge .end_loop
    
    # Calculate sound speeds for cells i-1, i, i+1
    # Cell i-1: byte offset = 56*i
    mov %r8, %r9
    imul $56, %r9
    
    movsd (%rsi, %r9), %xmm1       # rho_{i-1}
    movsd 32(%rsi, %r9), %xmm2     # p_{i-1}
    movsd 40(%rsi, %r9), %xmm3     # gamma_{i-1}
    
    maxsd %xmm0, %xmm1             # max(rho_{i-1}, tiny)
    mulsd %xmm2, %xmm3             # gamma_{i-1} * p_{i-1}
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm4            # c_{i-1} in xmm4
    
    # Cell i: byte offset = 56*(i+1)
    mov %r8, %r9
    add $1, %r9
    imul $56, %r9
    
    movsd (%rsi, %r9), %xmm1       # rho_i
    movsd 32(%rsi, %r9), %xmm2     # p_i
    movsd 40(%rsi, %r9), %xmm3     # gamma_i
    
    maxsd %xmm0, %xmm1
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm5            # c_i in xmm5
    
    # Cell i+1: byte offset = 56*(i+2)
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    
    movsd (%rsi, %r9), %xmm1       # rho_{i+1}
    movsd 32(%rsi, %r9), %xmm2     # p_{i+1}
    movsd 40(%rsi, %r9), %xmm3     # gamma_{i+1}
    
    maxsd %xmm0, %xmm1
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm6            # c_{i+1} in xmm6
    
    # Get pressures for p_min
    mov %r8, %r9
    imul $56, %r9
    movsd 32(%rsi, %r9), %xmm1     # p_{i-1}
    
    mov %r8, %r9
    add $1, %r9
    imul $56, %r9
    movsd 32(%rsi, %r9), %xmm2     # p_i
    
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    movsd 32(%rsi, %r9), %xmm3     # p_{i+1}
    
    # Compute p_min
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1             # xmm1 = p_min
    
    # Compute c_min
    movsd %xmm4, %xmm7
    minsd %xmm5, %xmm7
    minsd %xmm6, %xmm7             # xmm7 = c_min
    
    # Get velocities u_{i-1} and u_{i+1}
    mov %r8, %r9
    imul $56, %r9
    movsd 8(%rsi, %r9), %xmm2      # u_{i-1}
    
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    movsd 8(%rsi, %r9), %xmm8      # u_{i+1}
    
    # Compute D_i = 0.5 * (u_{i+1} - u_{i-1})
    subsd %xmm2, %xmm8
    divsd %xmm13, %xmm8            # divide by 2.0
    
    # Compute G_i = |0.5 * (p_{i+1} - p_{i-1})|
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    movsd 32(%rsi, %r9), %xmm2     # p_{i+1}
    
    mov %r8, %r9
    imul $56, %r9
    movsd 32(%rsi, %r9), %xmm3     # p_{i-1}
    
    subsd %xmm3, %xmm2
    divsd %xmm13, %xmm2            # divide by 2.0
    
    # Take absolute value: AND with 0x7FFFFFFFFFFFFFFF
    andpd .abs_mask(%rip), %xmm2   # xmm2 = G_i
    
    # Check first condition: G_i >= 0.5 * p_min
    movsd %xmm1, %xmm3
    mulsd %xmm11, %xmm3            # 0.5 * p_min
    
    xor %r9d, %r9d                 # r9d = 0 (result)
    comisd %xmm3, %xmm2            # compare G_i with 0.5*p_min
    jb .skip_check2                # if G_i < 0.5*p_min, jump
    
    # Check second condition: D_i <= -0.1 * c_min
    movsd %xmm7, %xmm3
    mulsd %xmm12, %xmm3            # 0.1 * c_min
    xorpd %xmm14, %xmm3            # negate to get -0.1*c_min
    
    comisd %xmm3, %xmm8            # compare D_i with -0.1*c_min
    ja .skip_check2                # if D_i > -0.1*c_min, jump
    
    # Both conditions true
    mov $1, %r9d
    
.skip_check2:
    mov %r9, (%rdx, %r8, 8)        # shock[i] = r9
    
    inc %r8
    jmp .loop_i
    
.end_loop:
    ret

.section .rodata
.const_0_5:
    .double 0.5
.const_0_1:
    .double 0.1
.const_2:
    .double 2.0
.sign_bit:
    .quad 0x8000000000000000
.align 16
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
