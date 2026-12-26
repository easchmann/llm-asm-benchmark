.text
.globl spark_cfldt

spark_cfldt:
    # %rdi = n (number of cells)
    # %rsi = q (pointer to array)
    # %xmm0 = dx
    # %xmm1 = cfl
    
    pxor %xmm2, %xmm2        # max_rate = 0.0
    
    test %rdi, %rdi
    jz .return_dbl_max
    
    xor %rcx, %rcx           # i = 0
    
.loop:
    mov %rcx, %rax
    imul $7, %rax            # rax = 7*i
    
    # Load values for cell i
    movsd (%rsi, %rax, 8), %xmm3        # rho = q[7*i + 0]
    movsd 8(%rsi, %rax, 8), %xmm4      # v_x = q[7*i + 1]
    movsd 32(%rsi, %rax, 8), %xmm5     # p = q[7*i + 4]
    movsd 40(%rsi, %rax, 8), %xmm6     # gamma = q[7*i + 5]
    
    # Calculate |v_x|
    movsd .abs_mask(%rip), %xmm7
    andpd %xmm7, %xmm4                 # Clear sign bit
    
    # Calculate sqrt(gamma * p / rho)
    mulsd %xmm5, %xmm6                 # gamma * p
    divsd %xmm3, %xmm6                 # gamma * p / rho
    sqrtsd %xmm6, %xmm6                # sqrt(gamma * p / rho)
    
    # Calculate rate = (|v_x| + sound_speed) / dx
    addsd %xmm6, %xmm4                 # |v_x| + sound_speed
    divsd %xmm0, %xmm4                 # divide by dx
    
    # Update maximum rate
    maxsd %xmm4, %xmm2
    
    inc %rcx
    cmp %rdi, %rcx
    jl .loop
    
    # Check if max_rate is zero
    pxor %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .return_dbl_max
    
    # Return cfl / max_rate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret
    
.return_dbl_max:
    movsd .dbl_max(%rip), %xmm0
    ret
    
.rodata
.align 8
.abs_mask:
    .quad 0x7fffffffffffffff
.align 8
.dbl_max:
    .quad 0x7fefffffffffffff
