.globl gesummv

gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y

    test %rdi, %rdi
    jle .Lend
    
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12
    xor %rax, %rax
    
.Louter_loop:
    cmp %rax, %r12
    jge .Lend_outer
    
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    mov %rax, %r10
    imul %r12, %r10
    lea (%rsi, %r10, 8), %r13
    lea (%rdx, %r10, 8), %r11
    
    xor %rbx, %rbx
    
.Linner_loop:
    cmp %rbx, %r12
    jge .Lend_inner
    
    movsd (%r13, %rbx, 8), %xmm4
    movsd (%r8, %rbx, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    movsd (%r11, %rbx, 8), %xmm4
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rbx
    jmp .Linner_loop
    
.Lend_inner:
    movsd %xmm2, (%rcx, %rax, 8)
    
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    
    movsd %xmm4, (%r9, %rax, 8)
    
    inc %rax
    jmp .Louter_loop
    
.Lend_outer:
    pop %r13
    pop %r12
    pop %rbx
    
.Lend:
    ret
