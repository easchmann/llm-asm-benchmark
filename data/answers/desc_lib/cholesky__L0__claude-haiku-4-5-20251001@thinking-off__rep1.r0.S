.globl cholesky
cholesky:
    # rdi = n, rsi = A
    # Return: rax = result (0 or j+1)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n, r13 = A
    mov %rdi, %r12
    mov %rsi, %r13
    
    # j = 0
    xor %r14, %r14          # r14 = j
    
.L_j_loop:
    cmp %r14, %r12          # if j >= n
    jle .L_done
    
    # d = A[j * n + j]
    mov %r14, %rax
    imul %r12, %rax         # rax = j * n
    add %r14, %rax          # rax = j * n + j
    movsd (%r13, %rax, 8), %xmm0  # xmm0 = d = A[j*n+j]
    
    # Inner loop k = 0 to j-1
    xor %r15, %r15          # r15 = k
    
.L_k_loop:
    cmp %r15, %r14          # if k >= j
    jle .L_k_done
    
    # d -= A[j * n + k] * A[j * n + k]
    mov %r14, %rax
    imul %r12, %rax         # rax = j * n
    add %r15, %rax          # rax = j * n + k
    movsd (%r13, %rax, 8), %xmm1  # xmm1 = A[j*n+k]
    mulsd %xmm1, %xmm1      # xmm1 = A[j*n+k]^2
    subsd %xmm1, %xmm0      # xmm0 = d - A[j*n+k]^2
    
    inc %r15
    jmp .L_k_loop
    
.L_k_done:
    # if (!(d > 0.0)) return j + 1
    xorpd %xmm1, %xmm1      # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    jbe .L_return_error      # if d <= 0, error
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0     # xmm0 = sqrt(d)
    
    # A[j * n + j] = d
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Save d in xmm2 for later use
    movsd %xmm0, %xmm2
    
    # Inner loop i = j+1 to n-1
    lea (%r14, 1), %rbx     # rbx = i = j + 1
    
.L_i_loop:
    cmp %rbx, %r12          # if i >= n
    jle .L_i_done
    
    # s = A[i * n + j]
    mov %rbx, %rax
    imul %r12, %rax         # rax = i * n
    add %r14, %rax          # rax = i * n + j
    movsd (%r13, %rax, 8), %xmm1  # xmm1 = s = A[i*n+j]
    
    # Inner loop k = 0 to j-1
    xor %r15, %r15          # r15 = k
    
.L_s_k_loop:
    cmp %r15, %r14          # if k >= j
    jle .L_s_k_done
    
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
    subsd %xmm3, %xmm1      # xmm1 = s - (A[i*n+k] * A[j*n+k])
    
    inc %r15
    jmp .L_s_k_loop
    
.L_s_k_done:
    # A[i * n + j] = s / d
    divsd %xmm2, %xmm1      # xmm1 = s / d
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm1, (%r13, %rax, 8)
    
    inc %rbx
    jmp .L_i_loop
    
.L_i_done:
    inc %r14
    jmp .L_j_loop
    
.L_return_error:
    mov %r14, %rax
    add $1, %rax             # rax = j + 1
    jmp .L_exit
    
.L_done:
    xor %rax, %rax          # rax = 0
    
.L_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
