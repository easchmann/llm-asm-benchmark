.globl syrk
syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Save arguments to callee-saved registers
    movq %rdi, %r12     # r12 = n
    movq %rsi, %r13     # r13 = m
    movq %rdx, %r14     # r14 = C
    movq %rcx, %rbx     # rbx = A
    # xmm0 = alpha, xmm1 = beta (use directly)
    
    xorq %r8, %r8       # r8 = i (outer loop variable)
    
loop_i:
    cmpq %r12, %r8      # if (i >= n) exit
    jge done
    
    # Phase 1: multiply C[i*n + j] by beta for j = 0 to i
    xorq %r9, %r9       # r9 = j
    
loop_j_beta:
    cmpq %r8, %r9       # if (j > i) go to phase 2
    jg loop_k_start
    
    movq %r8, %rax      # rax = i
    imulq %r12, %rax    # rax = i*n
    addq %r9, %rax      # rax = i*n + j
    
    movsd (%r14, %rax, 8), %xmm2    # xmm2 = C[i*n + j]
    mulsd %xmm1, %xmm2              # xmm2 *= beta
    movsd %xmm2, (%r14, %rax, 8)    # C[i*n + j] = xmm2
    
    incq %r9
    jmp loop_j_beta
    
loop_k_start:
    # Phase 2: for k = 0 to m-1, add alpha*A[i*m+k]*A[j*m+k] to C[i*n+j]
    xorq %r10, %r10     # r10 = k
    
loop_k:
    cmpq %r13, %r10     # if (k >= m) exit
    jge next_i
    
    # Load A[i*m + k]
    movq %r8, %rax      # rax = i
    imulq %r13, %rax    # rax = i*m
    addq %r10, %rax     # rax = i*m + k
    movsd (%rbx, %rax, 8), %xmm2    # xmm2 = A[i*m + k]
    
    # Inner loop: for j = 0 to i
    xorq %r9, %r9       # r9 = j
    
loop_j:
    cmpq %r8, %r9       # if (j > i) go to next k
    jg next_k
    
    # Load A[j*m + k]
    movq %r9, %rax      # rax = j
    imulq %r13, %rax    # rax = j*m
    addq %r10, %rax     # rax = j*m + k
    movsd (%rbx, %rax, 8), %xmm3    # xmm3 = A[j*m + k]
    
    # Compute alpha * A[i*m + k] * A[j*m + k]
    movsd %xmm2, %xmm4              # xmm4 = A[i*m + k]
    mulsd %xmm3, %xmm4              # xmm4 *= A[j*m + k]
    mulsd %xmm0, %xmm4              # xmm4 *= alpha
    
    # Update C[i*n + j] += result
    movq %r8, %rax      # rax = i
    imulq %r12, %rax    # rax = i*n
    addq %r9, %rax      # rax = i*n + j
    
    movsd (%r14, %rax, 8), %xmm5    # xmm5 = C[i*n + j]
    addsd %xmm4, %xmm5              # xmm5 += computed value
    movsd %xmm5, (%r14, %rax, 8)    # C[i*n + j] = xmm5
    
    incq %r9
    jmp loop_j
    
next_k:
    incq %r10
    jmp loop_k
    
next_i:
    incq %r8
    jmp loop_i
    
done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
