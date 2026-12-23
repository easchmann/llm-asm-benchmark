.globl gesummv
.text
gesummv:
    xor %r10, %r10
    
.outer_loop:
    cmp %rdi, %r10
    jge .done
    
    mov %r10, %r11
    imul %rdi, %r11
    
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    xor %rax, %rax
    
.inner_loop:
    cmp %rdi, %rax
    jge .inner_done
    
    mov %r11, %rcx
    add %rax, %rcx
    
    movsd (%rsi, %rcx, 8), %xmm4
    movsd (%rdx, %rcx, 8), %xmm5
    movsd (%r8, %rax, 8), %xmm6
    
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    inc %rax
    jmp .inner_loop
    
.inner_done:
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9, %r10, 8)
    
    inc %r10
    jmp .outer_loop
    
.done:
    ret
