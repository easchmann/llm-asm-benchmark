.section .rodata
.align 8
one:
    .double 1.0
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
dbl_max:
    .double 1.7976931348623157e+308

.text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive array)
    # xmm0 = dx
    # xmm1 = cfl
    
    push %rbp
    mov %rsp, %rbp
    
    # Initialize maxrate to 0
    xorpd %xmm2, %xmm2
    
    # Calculate 1/dx
    movsd one(%rip), %xmm3
    divsd %xmm0, %xmm3
    
    # Loop counter
    xor %rcx, %rcx
.loop:
    cmp %rcx, %rdi
    jbe .loop_end
    
    # Calculate offset to current cell: 7*i*8 = 56*i
    mov %rcx, %rax
    imul $56, %rax
    
    # Get density (rho) at q[7*i+0]
    movsd (%rsi, %rax), %xmm4
    
    # Get x-velocity (u) at q[7*i+1]
    movsd 8(%rsi, %rax), %xmm5
    
    # Get pressure (p) at q[7*i+4]
    movsd 32(%rsi, %rax), %xmm6
    
    # Get gamma at q[7*i+5]
    movsd 40(%rsi, %rax), %xmm7
    
    # Calculate |u|
    movsd %xmm5, %xmm8
    andpd abs_mask(%rip), %xmm8
    
    # Calculate sqrt(gamma * p / rho)
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9
    divsd %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9
    
    # Calculate rate = (|u| + sqrt(gamma * p / rho)) / dx
    addsd %xmm9, %xmm8
    mulsd %xmm3, %xmm8
    
    # Update maxrate if necessary
    comisd %xmm2, %xmm8
    jbe .no_update
    movsd %xmm8, %xmm2
.no_update:
    
    inc %rcx
    jmp .loop
    
.loop_end:
    # Check if maxrate is 0
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm2
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    
    pop %rbp
    ret
    
.return_dbl_max:
    # Return DBL_MAX
    movsd dbl_max(%rip), %xmm0
    pop %rbp
    ret
