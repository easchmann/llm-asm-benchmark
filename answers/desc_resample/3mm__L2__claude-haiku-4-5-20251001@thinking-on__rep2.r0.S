.text
.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save D and G pointers on the stack
    mov 48(%rbp), %rax
    mov %rax, -8(%rbp)
    mov 56(%rbp), %rax
    mov %rax, -16(%rbp)
    
    # Load matrix pointers into registers
    mov 16(%rbp), %r12      # A
    mov 24(%rbp), %r13      # B
    mov 32(%rbp), %r14      # F
    mov 40(%rbp), %r15      # C
    
    # Step 1: E = A * B (ni x nj)
    xor %rbx, %rbx          # i = 0
.s1_i:
    cmp %rdi, %rbx
    jge .s1_i_end
    
    xor %r10, %r10          # j = 0
.s1_j:
    cmp %rsi, %r10
    jge .s1_j_end
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r11, %r11          # k = 0
.s1_k:
    cmp %rdx, %r11
    jge .s1_k_end
    
    # A[i*nk + k]
    mov %rbx, %rax
    imul %rdx, %rax
    add %r11, %rax
    movsd (%r12,%rax,8), %xmm1
    
    # B[k*nj + j]
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .s1_k
    
.s1_k_end:
    # E[i*nj + j]
    mov %rbx, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r10
    jmp .s1_j
    
.s1_j_end:
    inc %rbx
    jmp .s1_i
    
.s1_i_end:
    
    # Step 2: F = C * D (nj x nl)
    mov -8(%rbp), %rax      # D
    
    xor %rbx, %rbx          # i = 0
.s2_i:
    cmp %rsi, %rbx
    jge .s2_i_end
    
    xor %r10, %r10          # j = 0
.s2_j:
    cmp %rcx, %r10
    jge .s2_j_end
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r11, %r11          # k = 0
.s2_k:
    cmp %r8, %r11
    jge .s2_k_end
    
    # C[i*nm + k]
    mov %rbx, %rdx
    imul %r8, %rdx
    add %r11, %rdx
    movsd (%r15,%rdx,8), %xmm1
    
    # D[k*nl + j]
    mov %r11, %rdx
    imul %rcx, %rdx
    add %r10, %rdx
    movsd (%rax,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .s2_k
    
.s2_k_end:
    # F[i*nl + j]
    mov %rbx, %rdx
    imul %rcx, %rdx
    add %r10, %rdx
    movsd %xmm0, (%r14,%rdx,8)
    
    inc %r10
    jmp .s2_j
    
.s2_j_end:
    inc %rbx
    jmp .s2_i
    
.s2_i_end:
    
    # Step 3: G = E * F (ni x nl)
    mov -16(%rbp), %r11     # G
    
    xor %rbx, %rbx          # i = 0
.s3_i:
    cmp %rdi, %rbx
    jge .s3_i_end
    
    xor %r10, %r10          # j = 0
.s3_j:
    cmp %rcx, %r10
    jge .s3_j_end
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rax, %rax          # k = 0
.s3_k:
    cmp %rsi, %rax
    jge .s3_k_end
    
    # E[i*nj + k]
    mov %rbx, %rdx
    imul %rsi, %rdx
    add %rax, %rdx
    movsd (%r9,%rdx,8), %xmm1
    
    # F[k*nl + j]
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r10, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .s3_k
    
.s3_k_end:
    # G[i*nl + j]
    mov %rbx, %rdx
    imul %rcx, %rdx
    add %r10, %rdx
    movsd %xmm0, (%r11,%rdx,8)
    
    inc %r10
    jmp .s3_j
    
.s3_j_end:
    inc %rbx
    jmp .s3_i
    
.s3_i_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
