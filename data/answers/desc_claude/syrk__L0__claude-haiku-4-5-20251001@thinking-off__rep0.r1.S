.globl syrk
.section .text
.align 16
syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp            # Allocate space for alpha and beta
    
    # Save arguments
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = m
    movsd %xmm0, -32(%rbp)   # [rbp-32] = alpha
    movsd %xmm1, -40(%rbp)   # [rbp-40] = beta
    mov %rdx, %r14           # r14 = C
    mov %rcx, %r15           # r15 = A
    
    # Main loop over rows i
    xor %rbx, %rbx           # rbx = i = 0
    
.loop_i:
    cmp %r12, %rbx
    jge .done
    
    # Multiply lower triangle row by beta
    # for j = 0 to i: C[i*n+j] *= beta
    movsd -40(%rbp), %xmm1   # xmm1 = beta
    xor %r8, %r8             # r8 = j = 0
    
.loop_j_beta:
    cmp %rbx, %r8
    jg .beta_done
    
    # C[i*n+j]
    mov %rbx, %rax
    imul %r12, %rax          # rax = i*n
    add %r8, %rax            # rax = i*n+j
    
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rax,8)
    
    inc %r8
    jmp .loop_j_beta
    
.beta_done:
    # Inner loop over k
    # for k = 0 to m-1:
    #   for j = 0 to i: C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
    
    xor %r9, %r9             # r9 = k = 0
    movsd -32(%rbp), %xmm0   # xmm0 = alpha
    
.loop_k:
    cmp %r13, %r9
    jge .k_done
    
    # Load A[i*m+k]
    mov %rbx, %rax
    imul %r13, %rax          # rax = i*m
    add %r9, %rax            # rax = i*m+k
    movsd (%r15,%rax,8), %xmm2  # xmm2 = A[i*m+k]
    
    # Compute alpha * A[i*m+k]
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3       # xmm3 = alpha * A[i*m+k]
    
    # Inner loop over j
    xor %r8, %r8             # r8 = j = 0
    
.loop_j_k:
    cmp %rbx, %r8
    jg .k_next
    
    # Load A[j*m+k]
    mov %r8, %rax
    imul %r13, %rax          # rax = j*m
    add %r9, %rax            # rax = j*m+k
    movsd (%r15,%rax,8), %xmm4  # xmm4 = A[j*m+k]
    
    # C[i*n+j] index
    mov %rbx, %rax
    imul %r12, %rax          # rax = i*n
    add %r8, %rax            # rax = i*n+j
    
    # C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
    movsd (%r14,%rax,8), %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r14,%rax,8)
    
    inc %r8
    jmp .loop_j_k
    
.k_next:
    inc %r9
    jmp .loop_k
    
.k_done:
    inc %rbx
    jmp .loop_i
    
.done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
