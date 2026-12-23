.globl spark_cfldt
spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .return_dblmax
    
    # Initialize R_max = 0.0
    xorpd %xmm2, %xmm2
    
    # Initialize loop counter i = 0
    xorq %rax, %rax
    
.loop_start:
    # Check if i >= n
    cmp %rax, %rdi
    jle .loop_end
    
    # Compute offset: 56*i (7*8 bytes per cell)
    mov %rax, %rcx
    imul $56, %rcx
    
    # Load primitive state: rho, u, p, gamma
    movsd (%rsi, %rcx), %xmm3       # xmm3 = rho_i at offset 0
    movsd 8(%rsi, %rcx), %xmm6      # xmm6 = u_i at offset 8
    movsd 32(%rsi, %rcx), %xmm4     # xmm4 = p_i at offset 32
    movsd 40(%rsi, %rcx), %xmm5     # xmm5 = gamma_i at offset 40
    
    # Compute a^2 = gamma * p / rho
    mulsd %xmm4, %xmm5              # xmm5 = gamma * p
    divsd %xmm3, %xmm5              # xmm5 = a^2
    
    # Compute sqrt(a^2)
    sqrtsd %xmm5, %xmm5             # xmm5 = sqrt(a^2)
    
    # Compute |u| = sqrt(u^2)
    mulsd %xmm6, %xmm6              # xmm6 = u^2
    sqrtsd %xmm6, %xmm6             # xmm6 = |u|
    
    # Compute s = |u| + sqrt(a^2)
    addsd %xmm5, %xmm6              # xmm6 = s
    
    # Compute R = s / dx
    divsd %xmm0, %xmm6              # xmm6 = R
    
    # Update R_max if R > R_max
    ucomisd %xmm2, %xmm6            # compare R with R_max
    jbe .skip_update                # if R <= R_max, skip update
    movsd %xmm6, %xmm2              # R_max = R
    
.skip_update:
    inc %rax                         # i++
    jmp .loop_start
    
.loop_end:
    # Check if R_max == 0
    xorpd %xmm3, %xmm3              # xmm3 = 0.0
    ucomisd %xmm3, %xmm2            # compare R_max with 0
    je .return_dblmax               # if R_max == 0, return DBL_MAX
    
    # Return cfl / R_max
    movsd %xmm1, %xmm0              # xmm0 = cfl
    divsd %xmm2, %xmm0              # xmm0 = cfl / R_max
    ret
    
.return_dblmax:
    # Return DBL_MAX = 0x7FEFFFFFFFFFFFFF
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
