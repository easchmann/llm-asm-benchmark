.globl cholesky

cholesky:
    # rdi = n
    # rsi = A (pointer to double array)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = A (pointer)
    mov %rdi, %r12
    mov %rsi, %r13
    
    # Check if n < 1
    cmp $1, %r12
    jl .L_return_0
    
    # j loop: for (long j = 0; j < n; j++)
    xor %r14, %r14          # r14 = j
    
.L_j_loop:
    cmp %r14, %r12
    jle .L_return_0
    
    # d = A[j * n + j]
    mov %r14, %rax
    imul %r12, %rax         # rax = j * n
    add %r14, %rax          # rax = j * n + j
    movsd (%r13, %rax, 8), %xmm0  # xmm0 = d = A[j*n+j]
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %r15, %r15          # r15 = k
    
.L_k_loop_1:
    cmp %r15, %r14
    jle .L_k_loop_1_end
    
    # d -= A[j * n + k] * A[j * n + k]
    mov %r14, %rax
    imul %r12, %rax         # rax = j * n
    add %r15, %rax          # rax = j * n + k
    movsd (%r13, %rax, 8), %xmm1  # xmm1 = A[j*n+k]
    mulsd %xmm1, %xmm1      # xmm1 = A[j*n+k] * A[j*n+k]
    subsd %xmm1, %xmm0      # xmm0 = d - A[j*n+k]^2
    
    inc %r15
    jmp .L_k_loop_1
    
.L_k_loop_1_end:
    # if (!(d > 0.0)) return j + 1
    xorpd %xmm1, %xmm1      # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    ja .L_d_positive        # jump if d > 0.0
    
    # d <= 0, return j + 1
    mov %r14, %rax
    add $1, %rax
    jmp .L_return
    
.L_d_positive:
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # A[j * n + j] = d
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Save d in xmm14 for later use
    movsd %xmm0, %xmm14
    
    # Inner loop: for (long i = j + 1; i < n; i++)
    mov %r14, %rbx
    add $1, %rbx            # rbx = i = j + 1
    
.L_i_loop:
    cmp %rbx, %r12
    jle .L_i_loop_end
    
    # s = A[i * n + j]
    mov %rbx, %rax
    imul %r12, %rax         # rax = i * n
    add %r14, %rax          # rax = i * n + j
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = s = A[i*n+j]
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %r15, %r15          # r15 = k
    
.L_k_loop_2:
    cmp %r15, %r14
    jle .L_k_loop_2_end
    
    # s -= A[i * n + k] * A[j * n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm3  # xmm3 = A[i*n+k]
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm4  # xmm4 = A[j*n+k]
    
    mulsd %xmm4, %xmm3      # xmm3 = A[i*n+k] * A[j*n+k]
    subsd %xmm3, %xmm2      # xmm2 = s - A[i*n+k]*A[j*n+k]
    
    inc %r15
    jmp .L_k_loop_2
    
.L_k_loop_2_end:
    # A[i * n + j] = s / d
    divsd %xmm14, %xmm2     # xmm2 = s / d
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13, %rax, 8)  # A[i*n+j] = s/d
    
    inc %rbx
    jmp .L_i_loop
    
.L_i_loop_end:
    # Next j
    inc %r14
    jmp .L_j_loop
    
.L_return_0:
    xor %rax, %rax
    
.L_return:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    ret
