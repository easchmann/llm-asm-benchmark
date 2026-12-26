.section .rodata
.align 8
one: .double 1.0
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
max_double: .quad 0x7FEFFFFFFFFFFFFF

.section .text
.globl spark_cfldt
spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (pointer to array of cells)
    # xmm0 = dx
    # xmm1 = cfl
    
    # Compute inv = 1.0 / dx
    movsd one(%rip), %xmm2
    divsd %xmm0, %xmm2
    
    # Initialize maxrate = 0.0
    pxor %xmm3, %xmm3
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Load abs_mask for computing absolute value (clears sign bit)
    movq abs_mask(%rip), %xmm9
    
    # Loop counter
    xor %rcx, %rcx
    
.loop:
    cmp %rdi, %rcx
    jge .done
    
    # Calculate address c = q + 7*i
    mov %rcx, %rax
    imul $56, %rax              # 7 doubles * 8 bytes = 56 bytes per cell
    add %rsi, %rax
    
    # Load primitive values for this cell
    movsd 8(%rax), %xmm4        # velocity x (c[1])
    movsd 40(%rax), %xmm5       # gamma (c[5])
    movsd 32(%rax), %xmm6       # pressure (c[4])
    movsd 0(%rax), %xmm7        # density (c[0])
    
    # u = abs(velocity x)
    andpd %xmm9, %xmm4
    
    # Compute sqrt(gamma * pressure / density)
    mulsd %xmm6, %xmm5          # xmm5 = gamma * pressure
    divsd %xmm7, %xmm5          # xmm5 = (gamma * pressure) / density
    sqrtsd %xmm5, %xmm5         # xmm5 = sqrt(gamma * pressure / density)
    
    # rate = (u + sqrt(...)) * inv
    addsd %xmm5, %xmm4          # xmm4 = u + sqrt(...)
    mulsd %xmm2, %xmm4          # xmm4 = rate
    
    # Compare rate * cfl with maxrate * cfl
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8          # xmm8 = rate * cfl
    movsd %xmm3, %xmm10
    mulsd %xmm1, %xmm10         # xmm10 = maxrate * cfl
    
    comisd %xmm10, %xmm8
    jbe .skip_update
    
    movsd %xmm4, %xmm3          # Update maxrate = rate
    
.skip_update:
    inc %rcx
    jmp .loop
    
.done:
    # Check if maxrate != 0.0
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.return_dbl_max:
    # Return DBL_MAX
    movsd max_double(%rip), %xmm0
    ret
