.section .rodata
.align 8
one_constant:
    .quad 0x3ff0000000000000
dbl_max_constant:
    .quad 0x7fefffffffffffff

.section .text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl
    
    # Load 1.0 and compute lambda = 1.0 / dx
    lea one_constant(%rip), %rax
    movsd (%rax), %xmm2
    divsd %xmm0, %xmm2
    
    # Initialize R* = 0
    xorpd %xmm3, %xmm3
    
    # Loop counter
    xor %rax, %rax
    
.loop:
    cmp %rax, %rdi
    jle .finish
    
    # Address of cell i: q + 56*i (7 doubles * 8 bytes)
    mov %rax, %rcx
    imul $56, %rcx
    add %rsi, %rcx
    
    # Load values: rho, vx, p, gamma at offsets 0, 8, 32, 40
    movsd 0(%rcx), %xmm4
    movsd 8(%rcx), %xmm5
    movsd 32(%rcx), %xmm6
    movsd 40(%rcx), %xmm7
    
    # Compute a^2 = gamma * p / rho
    movsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm4, %xmm8
    
    # Compute a = sqrt(a^2)
    sqrtsd %xmm8, %xmm8
    
    # Compute |vx| = max(vx, -vx)
    movsd %xmm5, %xmm9
    xorpd %xmm10, %xmm10
    subsd %xmm9, %xmm10
    maxsd %xmm10, %xmm9
    
    # Compute s = |vx| + a
    addsd %xmm8, %xmm9
    
    # Compute R = s * lambda
    mulsd %xmm2, %xmm9
    
    # Update R* = max(R*, R)
    maxsd %xmm9, %xmm3
    
    inc %rax
    jmp .loop
    
.finish:
    # Check if R* == 0
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    je .return_max
    
    # Return cfl / R*
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.return_max:
    # Return DBL_MAX
    lea dbl_max_constant(%rip), %rax
    movsd (%rax), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
