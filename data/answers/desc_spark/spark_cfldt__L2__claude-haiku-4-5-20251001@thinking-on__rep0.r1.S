.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (positive)
    # xmm1 = cfl (positive)
    
    # Compute lambda = 1/dx
    movsd one_const(%rip), %xmm2
    divsd %xmm0, %xmm2            # xmm2 = lambda = 1/dx
    
    # Save cfl for later use
    movsd %xmm1, %xmm3            # xmm3 = cfl
    
    # Initialize R* = 0
    xorpd %xmm4, %xmm4            # xmm4 = 0.0 (R*)
    
    # Initialize counter i = 0
    xor %rax, %rax                # rax = i = 0
    
.loop_cells:
    # Check if i < n
    cmp %rax, %rdi
    jle .loop_end
    
    # Calculate offset: 7*i (as element count, not bytes)
    mov %rax, %rcx
    imul $7, %rcx
    
    # Load cell data: rho, u, p, gamma
    movsd (%rsi,%rcx,8), %xmm5    # rho = q[7*i+0]
    movsd 8(%rsi,%rcx,8), %xmm6   # u = q[7*i+1]
    movsd 32(%rsi,%rcx,8), %xmm7  # p = q[7*i+4]
    movsd 40(%rsi,%rcx,8), %xmm8  # gamma = q[7*i+5]
    
    # Calculate a_i^2 = gamma * p / rho
    movsd %xmm8, %xmm9            # xmm9 = gamma
    mulsd %xmm7, %xmm9            # xmm9 = gamma * p
    divsd %xmm5, %xmm9            # xmm9 = a_i^2
    
    # Calculate a_i = sqrt(a_i^2)
    sqrtsd %xmm9, %xmm9           # xmm9 = a_i
    
    # Calculate |u_i| using sign bit clear
    movsd %xmm6, %xmm10           # xmm10 = u_i
    andpd abs_mask(%rip), %xmm10  # xmm10 = |u_i|
    
    # Calculate s_i = |u_i| + a_i
    addsd %xmm9, %xmm10           # xmm10 = s_i
    
    # Calculate R_i = s_i * lambda
    movsd %xmm10, %xmm11          # xmm11 = s_i
    mulsd %xmm2, %xmm11           # xmm11 = R_i
    
    # if R_i > R* then R* = R_i
    comisd %xmm11, %xmm4          # Compare R* (xmm4) with R_i (xmm11)
    jae .skip_update              # Jump if R* >= R_i
    
    movsd %xmm11, %xmm4           # R* = R_i
    
.skip_update:
    inc %rax
    jmp .loop_cells
    
.loop_end:
    # Compute result: if R* == 0, return DBL_MAX; else return cfl / R*
    xorpd %xmm0, %xmm0
    ucomisd %xmm4, %xmm0          # Compare R* with 0
    je .return_dbl_max
    
    # R* != 0, return cfl / R*
    movsd %xmm3, %xmm0            # xmm0 = cfl
    divsd %xmm4, %xmm0            # xmm0 = cfl / R*
    ret
    
.return_dbl_max:
    movsd dbl_max(%rip), %xmm0    # xmm0 = DBL_MAX
    ret

.section .rodata
.align 8
one_const:
    .quad 0x3ff0000000000000

.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.align 8
dbl_max:
    .quad 0x7fefffffffffffff
