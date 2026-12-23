.section .rodata
.align 8
dbl_max: .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    movsd %xmm0, %xmm2      # xmm2 = dx
    movsd %xmm1, %xmm3      # xmm3 = cfl
    
    # Compute 1/dx
    mov $1, %rax
    cvtsi2sd %rax, %xmm4
    divsd %xmm2, %xmm4      # xmm4 = 1/dx
    
    # Initialize maxrate to 0
    xorpd %xmm5, %xmm5      # xmm5 = maxrate = 0.0
    
    # Check if n <= 0
    cmp $0, %r12
    jle .return_result
    
    # Loop through cells
    xor %rbx, %rbx          # rbx = i = 0
    
.loop_cells:
    cmp %rbx, %r12
    jge .loop_end
    
    # Compute offset: 7*i*8
    mov %rbx, %rax
    imul $56, %rax          # rax = 7*i*8
    
    # Load values for cell i
    movsd (%r13, %rax), %xmm6       # xmm6 = rho[i] (offset 0)
    movsd 8(%r13, %rax), %xmm7      # xmm7 = u[i] (offset 1*8 = 8)
    movsd 32(%r13, %rax), %xmm8     # xmm8 = p[i] (offset 4*8 = 32)
    movsd 40(%r13, %rax), %xmm9     # xmm9 = gamma[i] (offset 5*8 = 40)
    
    # Compute |u[i]|
    movsd %xmm7, %xmm10
    mov $0x7fffffffffffffff, %rcx
    movq %rcx, %xmm11
    andpd %xmm11, %xmm10    # xmm10 = |u[i]|
    
    # Compute sqrt(gamma[i] * p[i] / rho[i])
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11     # xmm11 = gamma[i] * p[i]
    divsd %xmm6, %xmm11     # xmm11 = gamma[i] * p[i] / rho[i]
    sqrtsd %xmm11, %xmm11   # xmm11 = sqrt(gamma[i] * p[i] / rho[i])
    
    # Compute rate = (|u[i]| + sqrt(...)) * (1/dx)
    addsd %xmm11, %xmm10    # xmm10 = |u[i]| + sqrt(...)
    mulsd %xmm4, %xmm10     # xmm10 = rate
    
    # Update maxrate
    comisd %xmm10, %xmm5
    jge .no_update
    movsd %xmm10, %xmm5     # maxrate = rate
    
.no_update:
    inc %rbx
    jmp .loop_cells
    
.loop_end:
    # Check if maxrate is 0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm3, %xmm0      # xmm0 = cfl
    divsd %xmm5, %xmm0      # xmm0 = cfl / maxrate
    jmp .cleanup
    
.return_dbl_max:
    lea dbl_max(%rip), %rax
    movsd (%rax), %xmm0     # Load DBL_MAX into xmm0
    jmp .cleanup
    
.cleanup:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.return_result:
    lea dbl_max(%rip), %rax
    movsd (%rax), %xmm0
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_cfldt, .-spark_cfldt
