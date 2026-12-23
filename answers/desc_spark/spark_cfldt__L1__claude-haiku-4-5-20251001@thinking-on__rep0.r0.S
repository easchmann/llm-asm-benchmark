.globl spark_cfldt
spark_cfldt:
    # %rdi = n (long)
    # %rsi = q (const double *)
    # %xmm0 = dx (double)
    # %xmm1 = cfl (double)
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save dx and cfl
    movapd %xmm0, %xmm2  # %xmm2 = dx
    movapd %xmm1, %xmm3  # %xmm3 = cfl
    
    # Compute 1/dx
    movsd one(%rip), %xmm4  # %xmm4 = 1.0
    divsd %xmm2, %xmm4     # %xmm4 = 1/dx
    
    # Initialize maxrate to 0.0
    xorpd %xmm5, %xmm5  # %xmm5 = 0.0 (maxrate)
    
    # Preload sign_mask for absolute value computation
    movapd sign_mask(%rip), %xmm12
    
    # Loop counter: %rcx = i
    xorq %rcx, %rcx
    
.loop:
    cmpq %rdi, %rcx
    jge .done
    
    # Calculate byte offset: 56*i (7 doubles per cell * 8 bytes)
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load cell values: density at +0, u at +8, p at +32, gamma at +40
    movsd (%rsi, %rax), %xmm6      # %xmm6 = rho[i]
    movsd 8(%rsi, %rax), %xmm7     # %xmm7 = u[i]
    movsd 32(%rsi, %rax), %xmm8    # %xmm8 = p[i]
    movsd 40(%rsi, %rax), %xmm9    # %xmm9 = gamma[i]
    
    # Compute sqrt(gamma * p / rho)
    movapd %xmm9, %xmm10
    mulsd %xmm8, %xmm10    # %xmm10 = gamma * p
    divsd %xmm6, %xmm10    # %xmm10 = gamma * p / rho
    sqrtsd %xmm10, %xmm10  # %xmm10 = sqrt(gamma * p / rho)
    
    # Compute |u|
    movapd %xmm7, %xmm11
    andpd %xmm12, %xmm11   # %xmm11 = |u| (clear sign bit)
    
    # Compute |u| + sqrt(gamma * p / rho)
    addsd %xmm10, %xmm11
    
    # Compute rate = (...) / dx
    mulsd %xmm4, %xmm11    # %xmm11 = rate
    
    # Update maxrate if rate > maxrate
    ucomisd %xmm5, %xmm11
    jbe .skip_update
    movapd %xmm11, %xmm5
    
.skip_update:
    incq %rcx
    jmp .loop
    
.done:
    # Check if maxrate is 0
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    je .return_dbl_max
    
    # Return cfl / maxrate
    movapd %xmm3, %xmm0
    divsd %xmm5, %xmm0
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd dbl_max(%rip), %xmm0
    
.return:
    popq %rbp
    ret

.section .rodata
    .align 8
one:
    .double 1.0
sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
dbl_max:
    .double 1.7976931348623157e+308
