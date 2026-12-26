.globl cholesky
cholesky:
    xorq %r8, %r8
    
.L_j_loop:
    cmpq %r8, %rdi
    jge .L_return_0
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    xorq %r9, %r9
    
.L_k_loop_1:
    cmpq %r9, %r8
    jge .L_k_loop_1_done
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    incq %r9
    jmp .L_k_loop_1
    
.L_k_loop_1_done:
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_return_error
    
    sqrtsd %xmm0, %xmm0
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd %xmm0, (%rsi,%rax,8)
    
    movq %r8, %r10
    incq %r10
    
.L_i_loop:
    cmpq %r10, %rdi
    jge .L_i_loop_done
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    xorq %r11, %r11
    
.L_k_loop_2:
    cmpq %r11, %r8
    jge .L_k_loop_2_done
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm3
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    incq %r11
    jmp .L_k_loop_2
    
.L_k_loop_2_done:
    divsd %xmm0, %xmm2
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd %xmm2, (%rsi,%rax,8)
    
    incq %r10
    jmp .L_i_loop
    
.L_i_loop_done:
    incq %r8
    jmp .L_j_loop
    
.L_return_0:
    xorq %rax, %rax
    ret
    
.L_return_error:
    movq %r8, %rax
    incq %rax
    ret
