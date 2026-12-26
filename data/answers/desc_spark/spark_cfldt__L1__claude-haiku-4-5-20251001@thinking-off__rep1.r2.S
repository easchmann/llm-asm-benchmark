.section .rodata
.align 8
dbl_max: .double 1.7976931348623157e+308
one: .double 1.0

.section .text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    movsd %xmm0, %xmm2      # xmm2 = dx
    movsd %xmm1, %xmm3      # xmm3 = cfl
    
    # Compute 1/dx
    lea one(%rip), %rax
    movsd (%rax), %xmm4
    divsd %xmm2, %xmm4      # xmm4 = 1/dx
    
    # Initialize maxrate to 0
    xorpd %xmm5, %xmm5      # xmm5 = maxrate = 0.0
    
    cmp $0, %r12
    jle .return_dbl_max
    
    xor %rbx, %rbx          # rbx = i = 0
    
.loop_cells:
    cmp %rbx, %r12
    jge .loop_end
    
    mov %rbx, %rax
    imul $56, %rax
    
    movsd (%r13, %rax), %xmm6       # rho[i]
    movsd 8(%r13, %rax), %xmm7      # u[i]
    movsd 32(%r13, %rax), %xmm8     # p[i]
    movsd 40(%r13, %rax), %xmm9     # gamma[i]
    
    # |u[i]|
    movsd %xmm7, %xmm10
    mov $0x7fffffffffffffff, %rcx
    movq %rcx, %xmm11
    andpd %xmm11, %xmm10
    
    # sqrt(gamma * p / rho)
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11
    divsd %xmm6, %xmm11
    sqrtsd %xmm11, %xmm11
    
    # rate = (|u| + sqrt(...)) / dx
    addsd %xmm11, %xmm10
    mulsd %xmm4, %xmm10
    
    # maxrate = max(maxrate, rate)
    ucomisd %xmm10, %xmm5
    jnb .skip_update        # if maxrate >= rate, skip
    movsd %xmm10, %xmm5
    
.skip_update:
    inc %rbx
    jmp .loop_cells
    
.loop_end:
    # if maxrate == 0, return DBL_MAX
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    je .return_dbl_max
    
    # return cfl / maxrate
    movsd %xmm3, %xmm0
    divsd %xmm5, %xmm0
    jmp .cleanup
    
.return_dbl_max:
    lea dbl_max(%rip), %rax
    movsd (%rax), %xmm0
    
.cleanup:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_cfldt, .-spark_cfldt
