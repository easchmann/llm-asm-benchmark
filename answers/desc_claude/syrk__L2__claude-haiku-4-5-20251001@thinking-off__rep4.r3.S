.text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            # Align stack to 16 bytes (48 bytes pushed, +16 = 64)
    
    # Store parameters
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = m
    mov %rdx, %r14          # r14 = C
    mov %rcx, %r15          # r15 = A
    
    # Store alpha and beta on stack for easy access
    movsd %xmm0, 0(%rsp)    # alpha at rsp+0
    movsd %xmm1, 8(%rsp)    # beta at rsp+8
    
    # Loop over rows i from 0 to n-1
    xor %r8, %r8            # r8 = i (current row)
    
loop_i:
    cmp %r12, %r8
    jge done
    
    # Loop over columns j from 0 to i (lower triangle)
    xor %r9, %r9            # r9 = j (current column)
    
loop_j:
    cmp %r8, %r9
    jg next_i
    
    # Compute C[i*n + j] = alpha * sum_k(A[i*m + k] * A[j*m + k]) + beta * C[i*n + j]
    
    # Load C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax         # rax = i * n
    add %r9, %rax           # rax = i * n + j
    shl $3, %rax            # Multiply by 8 for double size
    movsd (%r14, %rax), %xmm2   # xmm2 = C[i*n + j]
    
    # Compute sum of A[i*m + k] * A[j*m + k] for k = 0 to m-1
    xorpd %xmm4, %xmm4      # xmm4 = accumulator (sum)
    xor %r10, %r10          # r10 = k
    
    # Process m elements
loop_k:
    cmp %r13, %r10
    jge k_done
    
    # Load A[i*m + k]
    mov %r8, %rax
    imul %r13, %rax         # rax = i * m
    add %r10, %rax          # rax = i * m + k
    shl $3, %rax            # rax = (i * m + k) * 8
    movsd (%r15, %rax), %xmm5   # xmm5 = A[i*m + k]
    
    # Load A[j*m + k]
    mov %r9, %rbx
    imul %r13, %rbx         # rbx = j * m
    add %r10, %rbx          # rbx = j * m + k
    shl $3, %rbx            # rbx = (j * m + k) * 8
    movsd (%r15, %rbx), %xmm6   # xmm6 = A[j*m + k]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5      # xmm5 = A[i*m + k] * A[j*m + k]
    addsd %xmm5, %xmm4      # xmm4 += xmm5
    
    inc %r10
    jmp loop_k
    
k_done:
    # Compute alpha * sum + beta * C[i*n + j]
    movsd 0(%rsp), %xmm0    # Load alpha
    movsd 8(%rsp), %xmm1    # Load beta
    
    mulsd %xmm0, %xmm4      # xmm4 = alpha * sum
    mulsd %xmm1, %xmm2      # xmm2 = beta * C[i*n + j]
    addsd %xmm2, %xmm4      # xmm4 = alpha * sum + beta * C[i*n + j]
    
    # Store result in C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax         # rax = i * n
    add %r9, %rax           # rax = i * n + j
    shl $3, %rax            # rax = (i * n + j) * 8
    movsd %xmm4, (%r14, %rax)   # C[i*n + j] = result
    
    inc %r9
    jmp loop_j
    
next_i:
    inc %r8
    jmp loop_i
    
done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
