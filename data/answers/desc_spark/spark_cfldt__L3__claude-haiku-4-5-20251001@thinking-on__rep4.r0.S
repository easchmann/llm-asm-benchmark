.globl spark_cfldt
spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to double array)
    # xmm0 = dx (cell width)
    # xmm1 = cfl (Courant number)
    
    # Pre-compute 1/dx
    movsd one(%rip), %xmm2
    divsd %xmm0, %xmm2    # xmm2 = 1/dx
    
    # Initialize max_rate = 0
    xorpd %xmm3, %xmm3
    
    # Check n > 0
    testq %rdi, %rdi
    jle done
    
    # Load abs mask into xmm8
    movq absmask(%rip), %r8
    movq %r8, %xmm8
    
    # Loop counter
    xorq %rcx, %rcx
    
.Lloop:
    # Compare with limit
    cmpq %rdi, %rcx
    jge done
    
    # Calculate byte offset: rcx * 56 (56 = 7 * 8 bytes per cell)
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load values from current cell
    movsd (%rsi, %rax), %xmm4           # density
    movsd 8(%rsi, %rax), %xmm5          # x-velocity
    movsd 32(%rsi, %rax), %xmm6         # pressure
    movsd 40(%rsi, %rax), %xmm7         # gamma
    
    # Take absolute value of x-velocity
    andpd %xmm8, %xmm5
    
    # Calculate sqrt(gamma * pressure / density)
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9                  # xmm9 = gamma * pressure
    divsd %xmm4, %xmm9                  # xmm9 = gamma * pressure / density
    sqrtsd %xmm9, %xmm9                 # xmm9 = sqrt(...)
    
    # rate = |x-velocity| + sqrt(gamma * pressure / density)
    addsd %xmm9, %xmm5
    
    # Multiply by 1/dx
    mulsd %xmm2, %xmm5
    
    # Update maximum rate
    maxsd %xmm5, %xmm3
    
    # Increment loop counter
    incq %rcx
    jmp .Lloop
    
done:
    # Check if max_rate is zero
    xorpd %xmm4, %xmm4
    ucomisd %xmm3, %xmm4
    je .Lreturn_max
    
    # Return cfl / max_rate
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.Lreturn_max:
    # Return DBL_MAX
    movsd dbl_max(%rip), %xmm0
    ret

.section .rodata
one:      .double 1.0
absmask:  .quad 0x7fffffffffffffff
dbl_max:  .double 1.7976931348623157e+308
