.text
.globl spark_cfldt
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    # Return: xmm0 (double)
    
    # Compute lambda = 1.0 / dx
    movabs $0x3ff0000000000000, %rax  # 1.0 as double
    movq %rax, %xmm2
    divsd %xmm0, %xmm2                # xmm2 = lambda = 1.0 / dx
    
    # Load -1.0 for absolute value computation
    movabs $0xbff0000000000000, %rax  # -1.0 as double
    movq %rax, %xmm4
    
    # Initialize R* = 0.0
    xorpd %xmm3, %xmm3
    
    # Loop counter i = 0
    xor %r10, %r10
    
.L_loop_start:
    # Check loop condition: i < n
    cmp %rdi, %r10
    jge .L_loop_end
    
    # Compute offset: 7*i (for indexing into q array)
    mov %r10, %r8
    imul $7, %r8
    
    # Load primitives for cell i
    # q[7*i+0] = rho, q[7*i+1] = u, q[7*i+4] = p, q[7*i+5] = gamma
    movsd (%rsi, %r8, 8), %xmm5      # rho_i
    movsd 8(%rsi, %r8, 8), %xmm6    # u_i (x-velocity)
    movsd 32(%rsi, %r8, 8), %xmm7   # p_i (pressure)
    movsd 40(%rsi, %r8, 8), %xmm8   # gamma_i
    
    # Compute |u_i| (absolute value of velocity)
    movsd %xmm6, %xmm9
    xorpd %xmm10, %xmm10             # xmm10 = 0.0
    comisd %xmm10, %xmm9             # Compare u_i with 0
    jae .L_u_nonnegative
    mulsd %xmm4, %xmm9               # If negative, multiply by -1.0
.L_u_nonnegative:
    
    # Compute a_i = sqrt(gamma_i * p_i / rho_i)
    movsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10              # gamma_i * p_i
    divsd %xmm5, %xmm10              # (gamma_i * p_i) / rho_i
    sqrtsd %xmm10, %xmm10            # sqrt(gamma_i * p_i / rho_i)
    
    # Compute s_i = |u_i| + a_i
    addsd %xmm10, %xmm9
    
    # Compute R_i = s_i * lambda
    mulsd %xmm2, %xmm9
    
    # Update R* if R_i > R* (note: cfl is > 0, so comparing R directly is valid)
    comisd %xmm3, %xmm9              # Compare R_i with R*
    jbe .L_skip_update               # If R_i <= R*, skip update
    movsd %xmm9, %xmm3               # Update R* = R_i
.L_skip_update:
    
    # Increment counter and continue loop
    add $1, %r10
    jmp .L_loop_start
    
.L_loop_end:
    # Compute return value: cfl / R* if R* != 0, else DBL_MAX
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm3             # Compare R* with 0
    je .L_return_dbl_max
    
    # Return cfl / R*
    movsd %xmm1, %xmm0               # xmm0 = cfl
    divsd %xmm3, %xmm0               # xmm0 = cfl / R*
    ret
    
.L_return_dbl_max:
    # Return DBL_MAX (largest finite double)
    movabs $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    ret
