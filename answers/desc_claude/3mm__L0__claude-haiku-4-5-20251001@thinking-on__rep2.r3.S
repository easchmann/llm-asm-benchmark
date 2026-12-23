.globl mm3
mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 48(%rsp), %r12      # r12 = A
    mov 56(%rsp), %r13      # r13 = B
    mov 64(%rsp), %rbx      # rbx = F
    mov 72(%rsp), %r14      # r14 = C
    mov 80(%rsp), %r15      # r15 = D
    
    mov %r8, %rbp           # rbp = nm (save before it gets clobbered)
    
    # First loop: E = A * B
    xor %r10, %r10          # i = 0
loop1_i:
    cmp %r10, %rdi
    jge done1
    
    xor %r11, %r11          # j = 0
loop1_j:
    cmp %r11, %rsi
    jge loop1_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop1_k:
    cmp %rax, %rdx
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
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm0, (%r9, %rax, 8)
    
    inc %r11
    jmp loop1_j
    
loop1_i_next:
    inc %r10
    jmp loop1_i
    
done1:
    # Second loop: F = C * D
    xor %r10, %r10          # i = 0
loop2_i:
    cmp %r10, %rsi
    jge done2
    
    xor %r11, %r11          # j = 0
loop2_j:
    cmp %r11, %rcx
    jge loop2_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop2_k:
    cmp %rax, %rbp          # rbp = nm (saved earlier)
    jge loop2_k_done
    
    mov %r10, %rdx
    imul %rbp, %rdx         # rdx = i * nm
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
    cmp %r10, %rdi
    jge done3
    
    xor %r11, %r11          # j = 0
loop3_j:
    cmp %r11, %rcx
    jge loop3_i_next
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
loop3_k:
    cmp %rax, %rsi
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
    mov 88(%rsp), %r8
    mov %r10, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd %xmm0, (%r8, %rdx, 8)
    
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
    ret
