# x86-64 assembly implementation of trmm
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

.globl trmm
.type trmm, @function
trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov %rdi, %r12        # r12 = m
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    movsd %xmm0, -8(%rsp) # store alpha on stack
    sub $8, %rsp
    
    # Process each row i of B (0 to m-1)
    xor %r8, %r8          # r8 = i (current row)
    
.loop_i:
    cmp %r12, %r8
    jge .done
    
    # Compute new B[i, :] = alpha * (A^T)[i, :] * B
    # (A^T)[i, j] = A[j, i] for j > i, 0 for j < i, 1 for j = i
    # So: B[i, j] = alpha * (B[i, j] + sum_{k=i+1}^{m-1} A[k, i] * B[k, j])
    
    # Process each column j of B (0 to n-1)
    xor %r9, %r9          # r9 = j (current column)
    
.loop_j:
    cmp %r13, %r9
    jge .next_i
    
    # Compute B[i, j] = alpha * (B[i, j] + sum_{k=i+1}^{m-1} A[k, i] * B[k, j])
    # Load B[i, j]
    mov %r8, %rax
    imul %r13, %rax       # rax = i * n
    add %r9, %rax         # rax = i * n + j
    movsd (%r15, %rax, 8), %xmm1  # xmm1 = B[i, j]
    
    # Sum: sum_{k=i+1}^{m-1} A[k, i] * B[k, j]
    xorpd %xmm2, %xmm2   # xmm2 = 0 (accumulator for sum)
    mov %r8, %r10        # r10 = i
    add $1, %r10         # r10 = i + 1
    
.loop_k:
    cmp %r12, %r10
    jge .sum_done
    
    # Load A[k, i]
    mov %r10, %rax
    imul %r12, %rax       # rax = k * m
    add %r8, %rax         # rax = k * m + i
    movsd (%r14, %rax, 8), %xmm3  # xmm3 = A[k, i]
    
    # Load B[k, j]
    mov %r10, %rax
    imul %r13, %rax       # rax = k * n
    add %r9, %rax         # rax = k * n + j
    movsd (%r15, %rax, 8), %xmm4  # xmm4 = B[k, j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3    # xmm3 = A[k, i] * B[k, j]
    addsd %xmm3, %xmm2    # xmm2 += A[k, i] * B[k, j]
    
    add $1, %r10
    jmp .loop_k
    
.sum_done:
    # xmm2 now contains sum_{k=i+1}^{m-1} A[k, i] * B[k, j]
    # B[i, j] = B[i, j] + xmm2 (no multiplication by A[i, i] = 1)
    addsd %xmm2, %xmm1   # xmm1 = B[i, j] + sum
    
    # Multiply by alpha
    movsd 8(%rsp), %xmm5  # xmm5 = alpha
    mulsd %xmm5, %xmm1    # xmm1 = alpha * (B[i, j] + sum)
    
    # Store back to B[i, j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    add $1, %r9
    jmp .loop_j
    
.next_i:
    add $1, %r8
    jmp .loop_i
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
