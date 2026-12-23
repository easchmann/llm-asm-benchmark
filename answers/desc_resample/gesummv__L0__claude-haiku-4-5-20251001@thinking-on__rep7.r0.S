.globl gesummv
.type gesummv, @function
gesummv:
    push %rbx
    push %r12
    push %r13
    
    xor %r13, %r13
    
.L_loop_i:
    cmp %r13, %rdi
    jge .L_end
    
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    
    xor %rax, %rax
    
.L_loop_j:
    cmp %rax, %rdi
    jge .L_end_j
    
    mov %r13, %r12
    imul %rdi, %r12
    add %rax, %r12
    
    vmovsd (%rsi,%r12,8), %xmm4
    vmovsd (%r8,%rax,8), %xmm5
    
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
    vmovsd (%rdx,%r12,8), %xmm4
    
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    
    inc %rax
    jmp .L_loop_j
    
.L_end_j:
    vmovsd %xmm2, (%rcx,%r13,8)
    
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    vmovsd %xmm2, (%r9,%r13,8)
    
    inc %r13
    jmp .L_loop_i
    
.L_end:
    pop %r13
    pop %r12
    pop %rbx
    ret
