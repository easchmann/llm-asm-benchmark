.globl spark_cfldt
.text
spark_cfldt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to array of doubles)
    # xmm0 = dx
    # xmm1 = cfl
    
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
    # Initialize max_rate to 0.0
    xorpd %xmm2, %xmm2
    
    testq %rdi, %rdi
    jle .return_dbl_max
    
    xorq %rcx, %rcx
    
    # Save dx and cfl
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    
    # Precompute 1/dx
    movsd .one(%rip), %xmm12
    divsd %xmm10, %xmm12
    
    # Store abs mask on stack
    movq $0x7fffffffffffffff, %rax
    movq %rax, -8(%rbp)
    
.loop_cells:
    cmpq %rdi, %rcx
    jge .loop_done
    
    # Calculate offset: 56*i
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load: density, vx, pressure, gamma
    movsd (%rsi, %rax), %xmm3      # density
    movsd 8(%rsi, %rax), %xmm4     # vx
    movsd 32(%rsi, %rax), %xmm5    # pressure
    movsd 40(%rsi, %rax), %xmm6    # gamma
    
    # |vx|
    movsd %xmm4, %xmm7
    andpd -8(%rbp), %xmm7
    
    # sound_speed = sqrt(gamma * pressure / density)
    movsd %xmm6, %xmm8
    mulsd %xmm5, %xmm8
    divsd %xmm3, %xmm8
    sqrtsd %xmm8, %xmm8
    
    # rate = |vx| + sound_speed
    addsd %xmm8, %xmm7
    
    # rate /= dx
    mulsd %xmm12, %xmm7
    
    # Update max_rate
    comisd %xmm7, %xmm2
    jge .skip_update
    movsd %xmm7, %xmm2
    
.skip_update:
    incq %rcx
    jmp .loop_cells
    
.loop_done:
    # Check if max_rate == 0
    xorpd %xmm3, %xmm3
    comisd %xmm2, %xmm3
    je .return_dbl_max
    
    # return cfl / max_rate
    movsd %xmm11, %xmm0
    divsd %xmm2, %xmm0
    
    movq %rbp, %rsp
    popq %rbp
    ret
    
.return_dbl_max:
    movq $0x7fefffffffffffff, %rax
    movq %rax, -16(%rbp)
    movsd -16(%rbp), %xmm0
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.one:
    .double 1.0
