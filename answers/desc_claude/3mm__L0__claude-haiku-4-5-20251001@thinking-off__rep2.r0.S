.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load pointers from stack
    mov 88(%rsp), %r10      # A
    mov 96(%rsp), %r11      # B
    mov 104(%rsp), %r12     # F
    mov 112(%rsp), %r13     # C
    mov 120(%rsp), %r14     # D
    mov 128(%rsp), %r15     # G
    
    mov %rdi, %rbx          # ni
    
    # Phase 1: E = A * B
    xor %rax, %rax
.L1_i:
    cmp %rbx, %rax
    jge .L1_done
    mov %rax, -8(%rbp)      # save i
    
    xor %rdi, %rdi
.L1_j:
    cmp %rsi, %rdi
    jge .L1_j_end
    
    mov -8(%rbp), %rax
    imul %rsi, %rax
    add %rdi, %rax
    movsd $0.0, %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    
    xor %r_k, %r_k
    movsd $0.0, %xmm1
.L1_k:
    cmp %rdx, %r_k
    jge .L1_k_end
    
    mov -8(%rbp), %rax
    imul %rdx, %rax
    add %r_k, %rax
    movsd (%r10, %rax, 8), %xmm0
    
    mov %r_k, %rax
    imul %rsi, %rax
    add %rdi, %rax
    movsd (%r11, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r_k
    jmp .L1_k
.L1_k_end:
    
    mov -8(%rbp), %rax
    imul %rsi, %rax
    add %rdi, %rax
    movsd %xmm1, (%r9, %rax, 8)
    
    inc %rdi
    jmp .L1_j
.L1_j_end:
    
    mov -8(%rbp), %rax
    inc %rax
    jmp .L1_i
.L1_done:
    
    # Phase 2: F = C * D
    xor %rax, %rax
.L2_i:
    cmp %rsi, %rax
    jge .L2_done
    mov %rax, -8(%rbp)
    
    xor %rdi, %rdi
.L2_j:
    cmp %rcx, %rdi
    jge .L2_j_end
    
    mov -8(%rbp), %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd $0.0, %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    
    xor %r_k, %r_k
    movsd $0.0, %xmm1
.L2_k:
    cmp %r8, %r_k
    jge .L2_k_end
    
    mov -8(%rbp), %rax
    imul %r8, %rax
    add %r_k, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    mov %r_k, %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r_k
    jmp .L2_k
.L2_k_end:
    
    mov -8(%rbp), %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd %xmm1, (%r12, %rax, 8)
    
    inc %rdi
    jmp .L2_j
.L2_j_end:
    
    mov -8(%rbp), %rax
    inc %rax
    jmp .L2_i
.L2_done:
    
    # Phase 3: G = E * F
    xor %rax, %rax
.L3_i:
    cmp %rbx, %rax
    jge .L3_done
    mov %rax, -8(%rbp)
    
    xor %rdi, %rdi
.L3_j:
    cmp %rcx, %rdi
    jge .L3_j_end
    
    mov -8(%rbp), %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd $0.0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    xor %r_k, %r_k
    movsd $0.0, %xmm1
.L3_k:
    cmp %rsi, %r_k
    jge .L3_k_end
    
    mov -8(%rbp), %rax
    imul %rsi, %rax
    add %r_k, %rax
    movsd (%r9, %rax, 8), %xmm0
    
    mov %r_k, %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd (%r12, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r_k
    jmp .L3_k
.L3_k_end:
    
    mov -8(%rbp), %rax
    imul %rcx, %rax
    add %rdi, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %rdi
    jmp .L3_j
.L3_j_end:
    
    mov -8(%rbp), %rax
    inc %rax
    jmp .L3_i
.L3_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
