.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Arguments:
    # %rdi = n (number of cells)
    # %rsi = q (pointer to state array)
    # %xmm0 = dx (cell width)
    # %xmm1 = cfl (Courant number)
    
    xorpd %xmm2, %xmm2          # max_rate = 0
    movsd %xmm1, %xmm3          # save cfl
    movsd %xmm0, %xmm4          # save dx
    
    xor %rax, %rax              # i = 0
    
.loop:
    cmp %rdi, %rax              # i < n?
    jge .done_loop
    
    # Compute byte offset: 56 * i (7 doubles per cell * 8 bytes each)
    mov %rax, %rcx
    imul $56, %rcx
    
    # Load primitive state for cell i
    movsd (%rsi, %rcx), %xmm5           # rho = q[7*i+0]
    movsd 8(%rsi, %rcx), %xmm6          # vx = q[7*i+1]
    movsd 32(%rsi, %rcx), %xmm7         # p = q[7*i+4]
    movsd 40(%rsi, %rcx), %xmm8         # gamma = q[7*i+5]
    
    # Compute sound speed: c = sqrt(gamma * p / rho)
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm5, %xmm9
    sqrtsd %xmm9, %xmm9
    
    # Compute |vx|
    movsd %xmm6, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jae .vx_nonnegative
    xorpd %xmm10, %xmm10
    subsd %xmm6, %xmm10
.vx_nonnegative:
    
    # Compute rate: (|vx| + c) / dx
    addsd %xmm9, %xmm10
    divsd %xmm4, %xmm10
    
    # Update max_rate if necessary
    comisd %xmm2, %xmm10
    jbe .skip_update
    movsd %xmm10, %xmm2
.skip_update:
    
    inc %rax
    jmp .loop
    
.done_loop:
    # Check if max_rate == 0
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm2
    je .return_dbl_max
    
    # Return cfl / max_rate
    movsd %xmm3, %xmm0
    divsd %xmm2, %xmm0
    ret
    
.return_dbl_max:
    # Return DBL_MAX (0x7FEFFFFFFFFFFFFF)
    mov $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
