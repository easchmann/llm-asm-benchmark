.global spark_cfldt
.text

spark_cfldt:
    # Arguments:
    # rdi: n (number of cells)
    # rsi: q (pointer to primitive state)
    # xmm0: dx
    # xmm1: cfl
    
    # Initialize maxrate to 0
    xorpd %xmm2, %xmm2     # maxrate = 0.0
    
    # Precompute 1/dx
    movsd .Lone(%rip), %xmm3
    divsd %xmm0, %xmm3    # xmm3 = 1/dx
    
    # Loop counter
    xor %rax, %rax        # i = 0
    
.Lloop:
    cmp %rdi, %rax
    jge .Lloop_end
    
    # Calculate offset: q + 7*i*8 = q + i*56
    mov %rax, %rcx
    imul $56, %rcx        # rcx = i * 56
    
    # Load values for cell i
    movsd (%rsi, %rcx), %xmm4       # rho = q[7*i]
    movsd 8(%rsi, %rcx), %xmm5      # u = q[7*i+1]
    movsd 32(%rsi, %rcx), %xmm6     # p = q[7*i+4]
    movsd 40(%rsi, %rcx), %xmm7     # gamma = q[7*i+5]
    
    # Compute |u|
    xorpd %xmm8, %xmm8
    movsd %xmm5, %xmm8
    andpd .Labs_mask(%rip), %xmm8   # Take absolute value of u
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9             # xmm9 = gamma * p
    divsd %xmm4, %xmm9             # xmm9 = (gamma * p) / rho
    sqrtsd %xmm9, %xmm9            # xmm9 = sqrt((gamma * p) / rho)
    
    # Compute rate = |u| + sqrt(gamma * p / rho)
    addsd %xmm8, %xmm9             # xmm9 = |u| + sqrt(...)
    
    # Compute rate = rate * (1/dx)
    mulsd %xmm3, %xmm9             # xmm9 = rate / dx
    
    # Update maxrate if rate > maxrate
    comisd %xmm2, %xmm9
    jbe .Lnot_greater
    movsd %xmm9, %xmm2             # maxrate = rate
    
.Lnot_greater:
    inc %rax
    jmp .Lloop
    
.Lloop_end:
    # Check if maxrate == 0
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    je .Lreturn_max
    
    # Compute cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret
    
.Lreturn_max:
    # Return DBL_MAX
    movsd .Ldbl_max(%rip), %xmm0
    ret

.section .rodata
.align 16
.Lone:
    .double 1.0
    
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0xFFFFFFFFFFFFFFFF
    
.align 8
.Ldbl_max:
    .quad 0x7FEFFFFFFFFFFFFF
