.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters in callee-saved registers
    mov %rdi, %r12  # ni
    mov %rsi, %r13  # nj
    mov %rdx, %r14  # nk
    mov %rcx, %r15  # nl
    mov %r8, %rbx   # nm
    mov %r9, %r10   # E
    
    # Load remaining parameters from stack
    mov 16(%rbp), %r8   # A
    mov 24(%rbp), %r9   # B
    mov 32(%rbp), %rax  # F
    mov 40(%rbp), %rcx  # C
    mov 48(%rbp), %rdx  # D
    mov 56(%rbp), %rsi  # G
    
    # Save F, C, D, G on stack for later use
    sub $32, %rsp
    mov %rax, 0(%rsp)   # F
    mov %rcx, 8(%rsp)   # C
    mov %rdx, 16(%rsp)  # D
    mov %rsi, 24(%rsp)  # G
    
    # Compute E = A * B (ni x nk * nk x nj = ni x nj)
    mov %r10, %rdi  # result = E
    mov %r8, %rsi   # mat1 = A
    mov %r9, %rdx   # mat2 = B
    mov %r12, %rcx  # a = ni
    mov %r14, %r8   # b = nk
    mov %r13, %r9   # c = nj
    call matmul
    
    # Compute F = C * D (nj x nm * nm x nl = nj x nl)
    mov 0(%rsp), %rdi   # result = F
    mov 8(%rsp), %rsi   # mat1 = C
    mov 16(%rsp), %rdx  # mat2 = D
    mov %r13, %rcx      # a = nj
    mov %rbx, %r8       # b = nm
    mov %r15, %r9       # c = nl
    call matmul
    
    # Compute G = E * F (ni x nj * nj x nl = ni x nl)
    mov 24(%rsp), %rdi  # result = G
    mov %r10, %rsi      # mat1 = E
    mov 0(%rsp), %rdx   # mat2 = F
    mov %r12, %rcx      # a = ni
    mov %r13, %r8       # b = nj
    mov %r15, %r9       # c = nl
    call matmul
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# matmul: computes result = mat1 * mat2
# rdi = result pointer (a x c matrix, row-major)
# rsi = mat1 pointer (a x b matrix, row-major)
# rdx = mat2 pointer (b x c matrix, row-major)
# rcx = a (number of rows in mat1 and result)
# r8 = b (number of columns in mat1, number of rows in mat2)
# r9 = c (number of columns in mat2 and result)
matmul:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    
    xor %r10, %r10  # i = 0
.Lloop_i:
    cmp %rcx, %r10
    jge .Ldone_i
    
    xor %r11, %r11  # j = 0
.Lloop_j:
    cmp %r9, %r11
    jge .Ldone_j
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    
    xor %r12, %r12  # k = 0
.Lloop_k:
    cmp %r8, %r12
    jge .Ldone_k
    
    # Compute index for mat1[i*b + k]
    mov %r10, %r13
    imul %r8, %r13
    add %r12, %r13
    movsd (%rsi, %r13, 8), %xmm1
    
    # Compute index for mat2[k*c + j]
    mov %r12, %r13
    imul %r9, %r13
    add %r11, %r13
    movsd (%rdx, %r13, 8), %xmm2
    
    # Accumulate: sum += mat1[i*b+k] * mat2[k*c+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .Lloop_k
    
.Ldone_k:
    # Compute index for result[i*c + j]
    mov %r10, %r13
    imul %r9, %r13
    add %r11, %r13
    movsd %xmm0, (%rdi, %r13, 8)
    
    inc %r11
    jmp .Lloop_j
    
.Ldone_j:
    inc %r10
    jmp .Lloop_i
    
.Ldone_i:
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    pop %rbp
    ret
