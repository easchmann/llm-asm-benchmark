.globl cholesky
.type cholesky, @function

/*
    rdi = n
    rsi = A (pointer to double array)
    
    Return value in rax: 0 on success, j+1 on failure
*/

cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = A
    xor %r14, %r14           # r14 = j (outer loop counter)
    
    # Outer loop: for (long j = 0; j < n; j++)
.L_outer_loop:
    cmp %r14, %r12
    jle .L_return_success
    
    # d = A[j * n + j]
    mov %r14, %rax
    imul %r12, %rax          # rax = j * n
    add %r14, %rax           # rax = j * n + j
    movsd (%r13,%rax,8), %xmm0  # xmm0 = d = A[j*n + j]
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %r15, %r15           # r15 = k
    
.L_inner_loop_d:
    cmp %r15, %r14
    jle .L_inner_loop_d_end
    
    # d -= A[j * n + k] * A[j * n + k]
    mov %r14, %rax
    imul %r12, %rax          # rax = j * n
    add %r15, %rax           # rax = j * n + k
    movsd (%r13,%rax,8), %xmm1  # xmm1 = A[j*n + k]
    mulsd %xmm1, %xmm1       # xmm1 = A[j*n + k] * A[j*n + k]
    subsd %xmm1, %xmm0       # xmm0 = d -= A[j*n + k]^2
    
    inc %r15
    jmp .L_inner_loop_d
    
.L_inner_loop_d_end:
    # if (!(d > 0.0)) return j + 1
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .L_return_failure
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0      # xmm0 = sqrt(d)
    
    # A[j * n + j] = d
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    # Save d in xmm14 for later use
    movsd %xmm0, %xmm14
    
    # Inner loop: for (long i = j + 1; i < n; i++)
    mov %r14, %rbx
    inc %rbx                  # rbx = i = j + 1
    
.L_inner_loop_i:
    cmp %rbx, %r12
    jle .L_inner_loop_i_end
    
    # s = A[i * n + j]
    mov %rbx, %rax
    imul %r12, %rax          # rax = i * n
    add %r14, %rax           # rax = i * n + j
    movsd (%r13,%rax,8), %xmm2  # xmm2 = s = A[i*n + j]
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %r15, %r15           # r15 = k
    
.L_inner_loop_s:
    cmp %r15, %r14
    jle .L_inner_loop_s_end
    
    # s -= A[i * n + k] * A[j * n + k]
    mov %rbx, %rax
    imul %r12, %rax          # rax = i * n
    add %r15, %rax           # rax = i * n + k
    movsd (%r13,%rax,8), %xmm3  # xmm3 = A[i*n + k]
    
    mov %r14, %rax
    imul %r12, %rax          # rax = j * n
    add %r15, %rax           # rax = j * n + k
    movsd (%r13,%rax,8), %xmm4  # xmm4 = A[j*n + k]
    
    mulsd %xmm4, %xmm3       # xmm3 = A[i*n + k] * A[j*n + k]
    subsd %xmm3, %xmm2       # xmm2 = s -= A[i*n + k] * A[j*n + k]
    
    inc %r15
    jmp .L_inner_loop_s
    
.L_inner_loop_s_end:
    # A[i * n + j] = s / d
    divsd %xmm14, %xmm2      # xmm2 = s / d
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13,%rax,8)  # A[i*n + j] = s / d
    
    inc %rbx
    jmp .L_inner_loop_i
    
.L_inner_loop_i_end:
    inc %r14
    jmp .L_outer_loop
    
.L_return_success:
    xor %rax, %rax           # return 0
    jmp .L_done
    
.L_return_failure:
    mov %r14, %rax
    inc %rax                  # return j + 1
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
