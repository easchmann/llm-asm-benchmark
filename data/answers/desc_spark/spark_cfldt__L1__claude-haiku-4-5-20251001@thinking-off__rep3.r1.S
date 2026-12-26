.section .text
.globl spark_cfldt

spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    push rbx
    
    # Save dx and cfl
    movsd %xmm0, -8(%rsp)
    sub $16, %rsp
    movsd %xmm1, -16(%rsp)
    add $8, %rsp
    
    # xmm2 = dx, xmm3 = cfl
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    
    # Initialize maxrate to 0
    xorpd %xmm4, %xmm4
    
    # i = 0
    xor %r8, %r8
    
.loop_cells:
    cmp %rdi, %r8
    jge .done_loop
    
    # Calculate base offset: 7*i*8 (bytes)
    mov %r8, %rax
    imul $56, %rax              # 7 * 8 = 56 bytes per cell
    
    # Load rho = q[7*i + 0]
    movsd (%rsi,%rax,1), %xmm5
    
    # Load u = q[7*i + 1]
    movsd 8(%rsi,%rax,1), %xmm6
    
    # Load p = q[7*i + 4]
    movsd 32(%rsi,%rax,1), %xmm7
    
    # Load gamma = q[7*i + 5]
    movsd 40(%rsi,%rax,1), %xmm8
    
    # Calculate |u|
    movsd %xmm6, %xmm9
    andpd .abs_mask(%rip), %xmm9
    
    # Calculate sqrt(gamma * p / rho)
    movsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    divsd %xmm5, %xmm10
    sqrtsd %xmm10, %xmm10
    
    # rate = (|u| + sqrt(gamma * p / rho)) / dx
    addsd %xmm10, %xmm9
    divsd %xmm2, %xmm9
    
    # Update maxrate if rate > maxrate
    comisd %xmm4, %xmm9
    jbe .skip_update
    movsd %xmm9, %xmm4
    
.skip_update:
    inc %r8
    jmp .loop_cells
    
.done_loop:
    # Check if maxrate == 0
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm3, %xmm0
    divsd %xmm4, %xmm0
    jmp .done
    
.return_dbl_max:
    # Return DBL_MAX
    mov $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    
.done:
    add $8, %rsp
    pop %rbx
    ret

.section .rodata
.align 8
.abs_mask:
    .quad 0x7fffffffffffffff
