.globl spark_cfldt
spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (grid spacing)
    # xmm1 = cfl (CFL number)
    
    # Calculate inv = 1.0 / dx
    mov $1, %eax
    cvtsi2sd %eax, %xmm2    # xmm2 = 1.0
    divsd %xmm0, %xmm2      # xmm2 = 1.0 / dx (inv)
    
    # Initialize maxrate = 0.0
    xorpd %xmm3, %xmm3      # xmm3 = 0.0
    
    # Save cfl for later
    movsd %xmm1, %xmm4      # xmm4 = cfl
    
    # Check n > 0
    test %rdi, %rdi
    jle .done_loop
    
    # Loop counter i = 0
    xor %r8, %r8
    
.cell_loop:
    # Check if i < n
    cmp %r8, %rdi
    jbe .done_loop
    
    # Calculate cell offset: 7*i*8 = 56*i
    mov %r8, %r9
    imul $56, %r9
    
    # Get pointer to cell i
    lea (%rsi, %r9), %r10
    
    # Load cell components
    movsd (%r10), %xmm5         # density (offset 0)
    movsd 8(%r10), %xmm6        # x-velocity (offset 8)
    movsd 32(%r10), %xmm7       # pressure (offset 32)
    movsd 40(%r10), %xmm8       # gamma (offset 40)
    
    # Calculate u = abs(x-velocity)
    xorpd %xmm9, %xmm9
    movsd %xmm6, %xmm10
    comisd %xmm9, %xmm10
    jnb .u_positive
    xorpd %xmm10, %xmm10
    subsd %xmm6, %xmm10
.u_positive:
    
    # Calculate sound speed = sqrt(gamma * pressure / density)
    movsd %xmm7, %xmm11
    mulsd %xmm8, %xmm11        # xmm11 = gamma * pressure
    divsd %xmm5, %xmm11        # xmm11 = gamma * pressure / density
    sqrtsd %xmm11, %xmm11      # xmm11 = sqrt(...)
    
    # Calculate rate = (u + sound_speed) * inv
    addsd %xmm10, %xmm11       # xmm11 = u + sound_speed
    mulsd %xmm2, %xmm11        # xmm11 = (u + sound_speed) * inv
    
    # Update maxrate if rate > maxrate
    comisd %xmm3, %xmm11
    jbe .skip_update
    movsd %xmm11, %xmm3
    
.skip_update:
    inc %r8
    jmp .cell_loop
    
.done_loop:
    # Check if maxrate != 0.0
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    je .return_max_double
    
    # Return cfl / maxrate
    movsd %xmm4, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.return_max_double:
    # Return DBL_MAX (0x7FEFFFFFFFFFFFFF)
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
