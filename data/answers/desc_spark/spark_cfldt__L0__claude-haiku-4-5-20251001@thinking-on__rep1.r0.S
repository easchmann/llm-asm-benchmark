.section .rodata
.align 8
dbl_one: .double 1.0
dbl_max: .quad 0x7FEFFFFFFFFFFFFF
sign_mask: .quad 0x7FFFFFFFFFFFFFFF

.text
.globl spark_cfldt

spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (grid spacing)
    # xmm1 = cfl (CFL number)
    
    # Calculate inv = 1.0 / dx
    lea dbl_one(%rip), %r10
    movsd (%r10), %xmm2             # xmm2 = 1.0
    divsd %xmm0, %xmm2             # xmm2 = inv = 1.0 / dx
    
    # Initialize maxrate = 0.0
    xorpd %xmm3, %xmm3             # xmm3 = 0.0 = maxrate
    
    # Load sign mask for absolute value (0x7FFFFFFFFFFFFFFF)
    lea sign_mask(%rip), %r10
    movsd (%r10), %xmm15           # xmm15 = sign mask
    
    # Initialize loop counter i = 0
    xor %rcx, %rcx                  # rcx = 0
    
.loop:
    # Check if i >= n
    cmp %rcx, %rdi                  # Compare i with n
    jle .loop_end
    
    # Calculate address of cell i: q + 56*i
    mov %rcx, %r10
    imul $56, %r10                  # r10 = 56*i
    add %rsi, %r10                  # r10 = q + 56*i (pointer to cell i)
    
    # Load u = abs(c[VELX]) where VELX is at offset 8
    movsd 8(%r10), %xmm4            # xmm4 = c[VELX]
    andpd %xmm15, %xmm4            # xmm4 = |c[VELX]|
    
    # Load c[PRES], c[GAMC], c[DENS]
    movsd 32(%r10), %xmm5          # xmm5 = c[PRES] (offset 32)
    movsd 40(%r10), %xmm6          # xmm6 = c[GAMC] (offset 40)
    movsd 0(%r10), %xmm7           # xmm7 = c[DENS] (offset 0)
    
    # Calculate sound speed: sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd %xmm6, %xmm8             # xmm8 = c[GAMC]
    mulsd %xmm5, %xmm8             # xmm8 = c[GAMC] * c[PRES]
    divsd %xmm7, %xmm8             # xmm8 = c[GAMC] * c[PRES] / c[DENS]
    sqrtsd %xmm8, %xmm8            # xmm8 = sqrt(...)
    
    # Calculate rate = (u + sqrt(...)) * inv
    addsd %xmm8, %xmm4             # xmm4 = |c[VELX]| + sqrt(...)
    mulsd %xmm2, %xmm4             # xmm4 = rate * inv
    
    # Compare: if (rate > maxrate)
    comisd %xmm3, %xmm4            # Compare rate with maxrate
    jbe .no_update                 # Jump if rate <= maxrate
    movsd %xmm4, %xmm3             # Update: maxrate = rate
    
.no_update:
    inc %rcx                        # i++
    jmp .loop
    
.loop_end:
    # Check if maxrate != 0.0
    xorpd %xmm4, %xmm4             # xmm4 = 0.0
    comisd %xmm4, %xmm3            # Compare maxrate with 0.0
    je .return_max_double
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0             # xmm0 = cfl
    divsd %xmm3, %xmm0             # xmm0 = cfl / maxrate
    ret
    
.return_max_double:
    # Return DBL_MAX
    lea dbl_max(%rip), %r10
    movsd (%r10), %xmm0
    ret
