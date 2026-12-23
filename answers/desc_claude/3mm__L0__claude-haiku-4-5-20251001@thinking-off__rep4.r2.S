.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rdx, %r14       # r14 = nk
    mov %rcx, %r15       # r15 = nl
    mov %r8, %rbx        # rbx = nm
    mov %r9, %r10        # r10 = E (saved early)
    
    # Phase 1: E = A * B
    xor %r8, %r8
.p1_i:
    cmp %r12, %r8
    jge .p1_done
    xor %r9, %r9
.p1_j:
    cmp %r13, %r9
    jge .p1_i_inc
    
    xorpd %xmm0, %xmm0
    xor %r11, %r11
.p1_k:
    cmp %r14, %r11
    jge .p1_k_end
    
    mov %r8, %rax
    imul %r14, %rax
    add %r11, %rax
    mov 16(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm1
    
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax
    mov 24(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    jmp .p1_k
    
.p1_k_end:
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r10,%rax,8)
    inc %r9
    jmp .p1_j
.p1_i_inc:
    inc %r8
    jmp .p1_i
.p1_done:
    
    # Phase 2: F = C * D
    xor %r8, %r8
.p2_i:
    cmp %r13, %r8
    jge .p2_done
    xor %r9, %r9
.p2_j:
    cmp %r15, %r9
    jge .p2_i_inc
    
    xorpd %xmm0, %xmm0
    xor %r11, %r11
.p2_k:
    cmp %rbx, %r11
    jge .p2_k_end
    
    mov %r8, %rax
    imul %rbx, %rax
    add %r11, %rax
    mov 40(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm1
    
    mov %r11, %rax
    imul %r15, %rax
    add %r9, %rax
    mov 48(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    jmp .p2_k
    
.p2_k_end:
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov 32(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax,8)
    inc %r9
    jmp .p2_j
.p2_i_inc:
    inc %r8
    jmp .p2_i
.p2_done:
    
    # Phase 3: G = E * F
    xor %r8, %r8
.p3_i:
    cmp %r12, %r8
    jge .p3_done
    xor %r9, %r9
.p3_j:
    cmp %r15, %r9
    jge .p3_i_inc
    
    xorpd %xmm0, %xmm0
    xor %r11, %r11
.p3_k:
    cmp %r13, %r11
    jge .p3_k_end
    
    mov %r8, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r10,%rax,8), %xmm1
    
    mov %r11, %rax
    imul %r15, %rax
    add %r9, %rax
    mov 32(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    jmp .p3_k
    
.p3_k_end:
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov 56(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax,8)
    inc %r9
    jmp .p3_j
.p3_i_inc:
    inc %r8
    jmp .p3_i
.p3_done:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
