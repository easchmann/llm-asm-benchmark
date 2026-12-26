.globl syrk

syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp           # Allocate space for local variables
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = m
    movsd %xmm0, -8(%rbp)   # save alpha on stack
    movsd %xmm1, -16(%rbp)  # save beta on stack
    mov %rdx, %r14           # r14 = C
    mov %rcx, %r15           # r15 = A
    
    xor %r8, %r8            # r8 = i (outer loop counter)
    
.loop_i:
    cmp %r12, %r8           # if i >= n, done
    jge .done
    
    # First, multiply C[i*n + j] by beta for j <= i
    mov %r8, %r9            # r9 = i
    imul %r12, %r9          # r9 = i*n
    
    xor %r10, %r10          # r10 = j (for beta scaling)
    
.loop_j_beta:
    cmp %r8, %r10           # if j > i, done with beta loop
    jg .end_beta
    
    mov %r9, %r11           # r11 = i*n + j
    add %r10, %r11
    imul $8, %r11           # convert to byte offset
    
    movsd (%r14, %r11), %xmm2
    movsd -16(%rbp), %xmm1  # load beta
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r14, %r11)
    
    inc %r10
    jmp .loop_j_beta
    
.end_beta:
    # Now accumulate: C[i*n+j] += alpha * A[i*m+k] * A[j*m+k] for k=0..m-1, j=0..i
    xor %rbx, %rbx          # rbx = k (inner accumulation loop)
    
.loop_k:
    cmp %r13, %rbx          # if k >= m, done with k loop
    jge .end_k
    
    # Load A[i*m + k]
    mov %r8, %rax           # rax = i
    imul %r13, %rax         # rax = i*m
    add %rbx, %rax          # rax = i*m + k
    imul $8, %rax           # byte offset
    movsd (%r15, %rax), %xmm2  # xmm2 = A[i*m+k]
    
    movsd -8(%rbp), %xmm3   # xmm3 = alpha
    mulsd %xmm3, %xmm2      # xmm2 = alpha * A[i*m+k]
    
    # Now update C[i*n+j] for j = 0 to i
    xor %r10, %r10          # r10 = j
    
.loop_j_acc:
    cmp %r8, %r10           # if j > i, done with j loop
    jg .end_j_acc
    
    # Load A[j*m + k]
    mov %r10, %rax          # rax = j
    imul %r13, %rax         # rax = j*m
    add %rbx, %rax          # rax = j*m + k
    imul $8, %rax           # byte offset
    movsd (%r15, %rax), %xmm4  # xmm4 = A[j*m+k]
    
    # Compute C[i*n+j] index
    mov %r8, %r11           # r11 = i
    imul %r12, %r11         # r11 = i*n
    add %r10, %r11          # r11 = i*n + j
    imul $8, %r11           # byte offset
    
    # C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
    movsd (%r14, %r11), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r14, %r11)
    
    inc %r10
    jmp .loop_j_acc
    
.end_j_acc:
    inc %rbx
    jmp .loop_k
    
.end_k:
    inc %r8
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
