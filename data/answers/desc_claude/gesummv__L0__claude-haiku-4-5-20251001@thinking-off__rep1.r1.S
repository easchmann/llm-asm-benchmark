.globl gesummv
.type gesummv, @function

gesummv:
    cmp $0, %rdi
    jle .L_end
    
    xor %r10, %r10
    
.L_outer_loop:
    cmp %r10, %rdi
    jge .L_end
    
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    xor %r11, %r11
    
.L_inner_loop:
    cmp %r11, %rdi
    jge .L_inner_done
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    shl $3, %rax
    
    movsd (%r8, %r11, 8), %xmm4
    
    movsd (%rsi, %rax), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    movsd (%rdx, %rax), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r11
    jmp .L_inner_loop
    
.L_inner_done:
    mov %r10, %rax
    shl $3, %rax
    movsd %xmm2, (%rcx, %rax)
    
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r9, %rax)
    
    inc %r10
    jmp .L_outer_loop
    
.L_end:
    ret
