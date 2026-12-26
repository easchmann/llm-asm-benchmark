.globl bicg
bicg:
    push %rbx
    
    mov 16(%rsp), %rax
    
    xor %r10, %r10
.outer_s:
    cmp %rdi, %r10
    jge .compute_s_done
    
    xorpd %xmm1, %xmm1
    xor %r11, %r11
    
.inner_s:
    cmp %rsi, %r11
    jge .compute_s_elem
    
    mov %r11, %rbx
    imulq %rdi, %rbx
    add %r10, %rbx
    
    movsd (%rdx, %rbx, 8), %xmm0
    movsd (%rax, %r11, 8), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r11
    jmp .inner_s
    
.compute_s_elem:
    movsd %xmm1, (%rcx, %r10, 8)
    inc %r10
    jmp .outer_s

.compute_s_done:
    xor %r10, %r10
.outer_q:
    cmp %rsi, %r10
    jge .compute_q_done
    
    xorpd %xmm1, %xmm1
    xor %r11, %r11
    
.inner_q:
    cmp %rdi, %r11
    jge .compute_q_elem
    
    mov %r10, %rbx
    imulq %rdi, %rbx
    add %r11, %rbx
    
    movsd (%rdx, %rbx, 8), %xmm0
    movsd (%r9, %r11, 8), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r11
    jmp .inner_q
    
.compute_q_elem:
    movsd %xmm1, (%r8, %r10, 8)
    inc %r10
    jmp .outer_q

.compute_q_done:
    pop %rbx
    ret
