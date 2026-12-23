.globl spark_cfldt
.text
spark_cfldt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to array of doubles)
    # xmm0 = dx
    # xmm1 = cfl
    
    pushq %rbx
    subq $8, %rsp
    
    # Initialize max_rate to 0.0
    xorpd %xmm2, %xmm2
    
    testq %rdi, %rdi
    jle .return_dbl_max_exit
    
    xorq %rcx, %rcx
    
    # Save dx and cfl
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    
    # Precompute 1/dx
    movl $1, %eax
    cvtsi2sdq %rax, %xmm12
    divsd %xmm10, %xmm12
    
    # Create abs mask on stack
    movq $0x7fffffffffffffff, %rax
    movq %rax, (%rsp)
    
.loop_cells:
    cmpq %rdi, %rcx
    jge .loop_done
    
    # Calculate offset: 7*i*8
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load cell data
    movsd (%rsi, %rax), %xmm3
    movsd 8(%rsi, %rax), %xmm4
    movsd 32(%rsi, %rax), %xmm5
    movsd 40(%rsi, %rax), %xmm6
    
    # Calculate |vx|
    movsd %xmm4, %xmm7
    andpd (%rsp), %xmm7
    
    # Calculate soundspeed
    movsd %xmm6, %xmm8
    mulsd %xmm5, %xmm8
    divsd %xmm3, %xmm8
    sqrtsd %xmm8, %xmm8
    
    # rate = |vx| + soundspeed
    addsd %xmm8, %xmm7
    
    # rate = rate / dx
    mulsd %xmm12, %xmm7
    
    # Update max_rate
    comisd %xmm2, %xmm7
    jbe .skip_update
    movsd %xmm7, %xmm2
    
.skip_update:
    incq %rcx
    jmp .loop_cells
    
.loop_done:
    # Check if max_rate is zero
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    je .return_dbl_max_exit
    
    # Result = cfl / max_rate
    movsd %xmm11, %xmm0
    divsd %xmm2, %xmm0
    addq $8, %rsp
    popq %rbx
    ret
    
.return_dbl_max_exit:
    movq $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    addq $8, %rsp
    popq %rbx
    ret
