.globl mvt
mvt:
    test %rdi, %rdi
    jz .done
    
    xor %r10, %r10
    
.loop1_i:
    cmp %rdi, %r10
    jge .loop1_done
    
    movsd (%rsi, %r10, 8), %xmm0
    xor %r11, %r11
    
.loop1_j:
    cmp %rdi, %r11
    jge .loop1_j_done
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd (%r9, %rax, 8), %xmm1
    movsd (%rcx, %r11, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop1_j
    
.loop1_j_done:
    movsd %xmm0, (%rsi, %r10, 8)
    inc %r10
    jmp .loop1_i
    
.loop1_done:
    xor %r10, %r10
    
.loop2_i:
    cmp %rdi, %r10
    jge .loop2_done
    
    movsd (%rdx, %r10, 8), %xmm0
    xor %r11, %r11
    
.loop2_j:
    cmp %rdi, %r11
    jge .loop2_j_done
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax
    movsd (%r9, %rax, 8), %xmm1
    movsd (%r8, %r11, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop2_j
    
.loop2_j_done:
    movsd %xmm0, (%rdx, %r10, 8)
    inc %r10
    jmp .loop2_i
    
.loop2_done:
.done:
    ret
