.globl mvt
mvt:
    test %rdi, %rdi
    jz .done
    
    xor %r10, %r10
    
.L_x1_loop_i:
    cmp %rdi, %r10
    jge .L_x1_done
    
    movsd (%rsi, %r10, 8), %xmm0
    xorpd %xmm1, %xmm1
    xor %r11, %r11
    
.L_x1_loop_j:
    cmp %rdi, %r11
    jge .L_x1_done_j
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd (%r9, %rax, 8), %xmm2
    mulsd (%rcx, %r11, 8), %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_x1_loop_j
    
.L_x1_done_j:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)
    inc %r10
    jmp .L_x1_loop_i
    
.L_x1_done:
    xor %r10, %r10
    
.L_x2_loop_i:
    cmp %rdi, %r10
    jge .L_x2_done
    
    movsd (%rdx, %r10, 8), %xmm0
    xorpd %xmm1, %xmm1
    xor %r11, %r11
    
.L_x2_loop_j:
    cmp %rdi, %r11
    jge .L_x2_done_j
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax
    movsd (%r9, %rax, 8), %xmm2
    mulsd (%r8, %r11, 8), %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_x2_loop_j
    
.L_x2_done_j:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    inc %r10
    jmp .L_x2_loop_i
    
.L_x2_done:
.done:
    ret
