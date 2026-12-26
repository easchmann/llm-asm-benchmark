.globl mm3
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 56(%rsp), %r12      # r12 = A
    mov 64(%rsp), %r13      # r13 = B
    mov 72(%rsp), %rbx      # rbx = F
    mov 80(%rsp), %r14      # r14 = C
    mov 88(%rsp), %r15      # r15 = D
    mov 96(%rsp), %rbp      # rbp = G
    
    # First loop: E = A * B
    xor %r10, %r10          # i = 0
loop1_i:
    cmp %rdi, %r10
    jge done1
    
    xor %r11, %r11          # j = 0
loop1_j:
    cmp %rsi, %r11
    jge loop1_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop1_k:
    cmp %rdx, %rax
    jge loop1_k_done
    
    mov %r10, %r8
    imul %rdx, %r8
    add %rax, %r8
    movsd (%r12, %r8, 8), %xmm1
    
    mov %rax, %r8
    imul %rsi, %r8
    add %r11, %r8
    movsd (%r13, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop1_k
    
loop1_k_done:
    mov %r10, %r8
    imul %rsi, %r8
    add %r11, %r8
    movsd %xmm0, (%r9, %r8, 8)
    
    inc %r11
    jmp loop1_j
    
loop1_i_next:
    inc %r10
    jmp loop1_i
    
done1:
    # Second loop: F = C * D
    xor %r10, %r10          # i = 0
loop2_i:
    cmp %rsi, %r10
    jge done2
    
    xor %r11, %r11          # j = 0
loop2_j:
    cmp %rcx, %r11
    jge loop2_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop2_k:
    cmp %r8, %rax
    jge loop2_k_done
    
    mov %r10, %rdx
    imul %r8, %rdx
    add %rax, %rdx
    movsd (%r14, %rdx, 8), %xmm1
    
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd (%r15, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop2_k
    
loop2_k_done:
    mov %r10, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd %xmm0, (%rbx, %rdx, 8)
    
    inc %r11
    jmp loop2_j
    
loop2_i_next:
    inc %r10
    jmp loop2_i
    
done2:
    # Third loop: G = E * F
    xor %r10, %r10          # i = 0
loop3_i:
    cmp %rdi, %r10
    jge done3
    
    xor %r11, %r11          # j = 0
loop3_j:
    cmp %rcx, %r11
    jge loop3_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop3_k:
    cmp %rsi, %rax
    jge loop3_k_done
    
    mov %r10, %rdx
    imul %rsi, %rdx
    add %rax, %rdx
    movsd (%r9, %rdx, 8), %xmm1
    
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd (%rbx, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp loop3_k
    
loop3_k_done:
    mov %r10, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd %xmm0, (%rbp, %rdx, 8)
    
    inc %r11
    jmp loop3_j
    
loop3_i_next:
    inc %r10
    jmp loop3_i
    
done3:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
