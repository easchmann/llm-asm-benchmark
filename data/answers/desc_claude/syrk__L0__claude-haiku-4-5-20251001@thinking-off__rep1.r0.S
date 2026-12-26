.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n
# rsi = m
# rdx = alpha (double, in xmm0)
# rcx = beta (double, in xmm1)
# r8 = C (pointer)
# r9 = A (pointer)

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = m
    movsd %xmm0, -8(%rsp)    # save alpha on stack
    sub $8, %rsp
    movsd %xmm1, (%rsp)      # save beta on stack
    mov %r8, %r14            # r14 = C
    mov %r9, %r15            # r15 = A
    
    # Outer loop: for i = 0 to n-1
    xor %r10, %r10           # r10 = i
    
.loop_i:
    cmp %r10, %r12
    jle .done
    
    # First pass: multiply C[i*n + j] by beta for j <= i
    movsd (%rsp), %xmm1      # xmm1 = beta
    xor %r11, %r11           # r11 = j
    
.loop_j_beta:
    cmp %r11, %r10
    jl .loop_j_beta_end
    
    # C[i*n + j] *= beta
    mov %r10, %rax
    imul %r12, %rax          # rax = i * n
    add %r11, %rax           # rax = i * n + j
    shl $3, %rax             # rax = (i*n + j) * 8
    
    movsd (%r14, %rax), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax)
    
    inc %r11
    jmp .loop_j_beta
    
.loop_j_beta_end:
    
    # Second pass: for k = 0 to m-1
    xor %rbx, %rbx           # rbx = k
    
.loop_k:
    cmp %rbx, %r13
    jle .loop_k_end
    
    # Load A[i * m + k]
    mov %r10, %rax
    imul %r13, %rax          # rax = i * m
    add %rbx, %rax           # rax = i * m + k
    shl $3, %rax             # rax = (i*m + k) * 8
    movsd (%r15, %rax), %xmm2  # xmm2 = A[i*m + k]
    
    movsd -8(%rsp), %xmm3    # xmm3 = alpha
    mulsd %xmm3, %xmm2       # xmm2 = alpha * A[i*m + k]
    
    # Inner loop: for j = 0 to i
    xor %r11, %r11           # r11 = j
    
.loop_j_k:
    cmp %r11, %r10
    jl .loop_j_k_end
    
    # Load A[j * m + k]
    mov %r11, %rax
    imul %r13, %rax          # rax = j * m
    add %rbx, %rax           # rax = j * m + k
    shl $3, %rax             # rax = (j*m + k) * 8
    movsd (%r15, %rax), %xmm4  # xmm4 = A[j*m + k]
    
    # C[i*n + j] += alpha * A[i*m + k] * A[j*m + k]
    mov %r10, %rax
    imul %r12, %rax          # rax = i * n
    add %r11, %rax           # rax = i * n + j
    shl $3, %rax             # rax = (i*n + j) * 8
    
    movsd (%r14, %rax), %xmm0
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5       # xmm5 = alpha * A[i*m + k] * A[j*m + k]
    addsd %xmm5, %xmm0
    movsd %xmm0, (%r14, %rax)
    
    inc %r11
    jmp .loop_j_k
    
.loop_j_k_end:
    inc %rbx
    jmp .loop_k
    
.loop_k_end:
    inc %r10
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
