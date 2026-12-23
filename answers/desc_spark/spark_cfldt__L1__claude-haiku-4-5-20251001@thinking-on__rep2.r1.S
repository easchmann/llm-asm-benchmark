.globl spark_cfldt
spark_cfldt:
    # rdi = n
    # rsi = q (pointer to array)
    # xmm0 = dx
    # xmm1 = cfl
    
    # xmm2 will hold maxrate (initially 0)
    xorpd %xmm2, %xmm2
    
    # Compute 1/dx and store in xmm3
    mov $1, %r8d
    cvtsi2sd %r8d, %xmm3
    divsd %xmm0, %xmm3   # xmm3 = 1/dx
    
    # Check if n <= 0 (though problem guarantees n >= 1)
    cmp $0, %rdi
    jle .ret_dbl_max
    
    # rcx will be loop counter
    xor %rcx, %rcx
    
.loop:
    # Check if we've processed all cells
    cmp %rdi, %rcx
    jge .compute_result
    
    # Calculate offset for cell i: 56*i bytes (7 doubles per cell)
    mov %rcx, %rax
    imul $56, %rax
    
    # Load values from cell i
    movsd (%rsi, %rax, 1), %xmm4    # rho at q[7*i+0]
    movsd 8(%rsi, %rax, 1), %xmm5   # u at q[7*i+1]
    movsd 32(%rsi, %rax, 1), %xmm6  # p at q[7*i+4]
    movsd 40(%rsi, %rax, 1), %xmm7  # gamma at q[7*i+5]
    
    # Compute |u|: use max(u, -u)
    movsd %xmm5, %xmm8
    xorpd %xmm10, %xmm10   # xmm10 = 0
    subsd %xmm8, %xmm10    # xmm10 = -u
    maxsd %xmm10, %xmm8    # xmm8 = max(u, -u) = |u|
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9  # xmm9 = gamma * p
    divsd %xmm4, %xmm9  # xmm9 = (gamma * p) / rho
    sqrtsd %xmm9, %xmm9 # xmm9 = sqrt(gamma * p / rho)
    
    # Compute rate = (|u| + sqrt(...)) * (1/dx)
    addsd %xmm8, %xmm9  # xmm9 = |u| + sqrt(gamma*p/rho)
    mulsd %xmm3, %xmm9  # xmm9 = rate
    
    # Update maxrate if rate > maxrate
    comisd %xmm2, %xmm9
    jbe .skip_update
    movsd %xmm9, %xmm2
    
.skip_update:
    inc %rcx
    jmp .loop
    
.compute_result:
    # Check if maxrate == 0
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    je .ret_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret
    
.ret_dbl_max:
    # Return DBL_MAX = 0x7FEFFFFFFFFFFFFF
    mov $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
