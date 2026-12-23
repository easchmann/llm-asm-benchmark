.section .rodata
one_const: .double 1.0
dbl_max_bits: .quad 0x7fefffffffffffff

.text
.globl spark_cfldt
spark_cfldt:
    # rdi = n (number of cells)
    # rsi = q (primitive state array)
    # xmm0 = dx (cell size)
    # xmm1 = cfl (CFL number)
    # Return value in xmm0
    
    # Calculate inv = 1.0 / dx
    movsd one_const(%rip), %xmm2
    divsd %xmm0, %xmm2
    
    # maxrate = 0.0
    xorpd %xmm3, %xmm3
    
    # Check if n > 0
    test %rdi, %rdi
    jle .compute_result
    
    # Initialize loop counter i = 0
    xor %rcx, %rcx
    
.loop:
    # Check loop condition i < n
    cmp %rcx, %rdi
    jle .compute_result
    
    # Compute address of cell i: rax = q + 56*i (7 doubles * 8 bytes)
    mov %rcx, %rax
    imul $56, %rax
    add %rsi, %rax
    
    # Load primitive variables for cell i
    movsd 0(%rax), %xmm4        # density = q[7*i+0]
    movsd 8(%rax), %xmm5        # velx = q[7*i+1]
    movsd 32(%rax), %xmm6       # pressure = q[7*i+4]
    movsd 40(%rax), %xmm7       # gamma = q[7*i+5]
    
    # Compute u = abs(velx)
    xorpd %xmm8, %xmm8
    subsd %xmm5, %xmm8          # xmm8 = 0 - velx = -velx
    maxsd %xmm5, %xmm8          # xmm8 = max(-velx, velx) = abs(velx)
    
    # Compute sqrt(gamma * pressure / density)
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9          # xmm9 = gamma * pressure
    divsd %xmm4, %xmm9          # xmm9 = gamma * pressure / density
    sqrtsd %xmm9, %xmm9         # xmm9 = sqrt(...)
    
    # Compute rate = (u + sqrt(...)) * inv
    addsd %xmm8, %xmm9          # xmm9 = u + sqrt(...)
    mulsd %xmm2, %xmm9          # xmm9 = (u + sqrt(...)) * inv
    
    # Update maxrate if rate > maxrate
    ucomisd %xmm3, %xmm9        # Compare rate with maxrate
    jbe .skip_max_update        # Jump if rate <= maxrate
    movsd %xmm9, %xmm3          # maxrate = rate
    
.skip_max_update:
    # Continue loop
    inc %rcx
    jmp .loop
    
.compute_result:
    # Return (maxrate != 0.0) ? cfl / maxrate : DBL_MAX
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm3        # Compare maxrate with 0
    je .return_infinity
    
    # maxrate != 0, return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.return_infinity:
    # maxrate == 0, return DBL_MAX
    movq dbl_max_bits(%rip), %xmm0
    ret
