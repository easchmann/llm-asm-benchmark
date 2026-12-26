.globl gemver

gemver:
    # Function: void gemver(long n, double alpha, double beta, double *A, const double *u1, 
    #                       const double *v1, const double *u2, const double *v2, double *w, 
    #                       double *x, const double *y, const double *z)
    #
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack offsets (System V AMD64 ABI):
    # 8(rsp) = w
    # 16(rsp) = x
    # 24(rsp) = y
    # 32(rsp) = z
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    # Save arguments on stack
    movsd %xmm0, -8(%rbp)          # alpha
    movsd %xmm1, -16(%rbp)         # beta
    
    mov 8(%rbp), %r10            # w
    mov 16(%rbp), %r11           # x
    mov 24(%rbp), %r12           # y
    mov 32(%rbp), %r13           # z
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    # -8(%rbp) = alpha, -16(%rbp) = beta
    
    # Step 1: A += u1 * v1^T (outer product)
    # A[i*n+j] += u1[i] * v1[j]
    xor %rax, %rax              # i = 0
.loop1_i:
    cmp %rdi, %rax
    jge .loop1_done
    
    movsd (%rdx,%rax,8), %xmm2  # u1[i]
    xor %r14, %r14              # j = 0
    
.loop1_j:
    cmp %rdi, %r14
    jge .loop1_i_next
    
    mov %rax, %r15              # i
    imul %rdi, %r15             # i*n
    add %r14, %r15              # i*n + j
    
    movsd (%rcx,%r14,8), %xmm3  # v1[j]
    mulsd %xmm2, %xmm3          # u1[i] * v1[j]
    addsd (%rsi,%r15,8), %xmm3  # A[i*n+j] += u1[i] * v1[j]
    movsd %xmm3, (%rsi,%r15,8)
    
    inc %r14
    jmp .loop1_j
    
.loop1_i_next:
    inc %rax
    jmp .loop1_i
    
.loop1_done:
    # Step 2: A += u2 * v2^T (outer product)
    xor %rax, %rax              # i = 0
.loop2_i:
    cmp %rdi, %rax
    jge .loop2_done
    
    movsd (%r8,%rax,8), %xmm2   # u2[i]
    xor %r14, %r14              # j = 0
    
.loop2_j:
    cmp %rdi, %r14
    jge .loop2_i_next
    
    mov %rax, %r15              # i
    imul %rdi, %r15             # i*n
    add %r14, %r15              # i*n + j
    
    movsd (%r9,%r14,8), %xmm3   # v2[j]
    mulsd %xmm2, %xmm3          # u2[i] * v2[j]
    addsd (%rsi,%r15,8), %xmm3  # A[i*n+j] += u2[i] * v2[j]
    movsd %xmm3, (%rsi,%r15,8)
    
    inc %r14
    jmp .loop2_j
    
.loop2_i_next:
    inc %rax
    jmp .loop2_i
    
.loop2_done:
    # Step 3: x += beta * A^T * y + z
    # x[i] += beta * sum(A[j*n+i] * y[j]) + z[i]
    xor %rax, %rax              # i = 0
.loop3_i:
    cmp %rdi, %rax
    jge .loop3_done
    
    xorpd %xmm3, %xmm3          # sum = 0
    xor %r14, %r14              # j = 0
    
.loop3_j:
    cmp %rdi, %r14
    jge .loop3_j_done
    
    mov %r14, %r15              # j
    imul %rdi, %r15             # j*n
    add %rax, %r15              # j*n + i (A[j*n+i])
    
    movsd (%rsi,%r15,8), %xmm4  # A[j*n+i]
    movsd (%r12,%r14,8), %xmm5  # y[j]
    mulsd %xmm5, %xmm4          # A[j*n+i] * y[j]
    addsd %xmm4, %xmm3          # sum += A[j*n+i] * y[j]
    
    inc %r14
    jmp .loop3_j
    
.loop3_j_done:
    movsd -16(%rbp), %xmm4      # beta
    mulsd %xmm4, %xmm3          # beta * sum
    movsd (%r13,%rax,8), %xmm5  # z[i]
    addsd %xmm5, %xmm3          # beta * sum + z[i]
    addsd (%r11,%rax,8), %xmm3  # x[i] + beta * sum + z[i]
    movsd %xmm3, (%r11,%rax,8)  # x[i] = ...
    
    inc %rax
    jmp .loop3_i
    
.loop3_done:
    # Step 4: w += alpha * A * x
    # w[i] += alpha * sum(A[i*n+j] * x[j])
    xor %rax, %rax              # i = 0
.loop4_i:
    cmp %rdi, %rax
    jge .loop4_done
    
    xorpd %xmm3, %xmm3          # sum = 0
    xor %r14, %r14              # j = 0
    
.loop4_j:
    cmp %rdi, %r14
    jge .loop4_j_done
    
    mov %rax, %r15              # i
    imul %rdi, %r15             # i*n
    add %r14, %r15              # i*n + j
    
    movsd (%rsi,%r15,8), %xmm4  # A[i*n+j]
    movsd (%r11,%r14,8), %xmm5  # x[j]
    mulsd %xmm5, %xmm4          # A[i*n+j] * x[j]
    addsd %xmm4, %xmm3          # sum += A[i*n+j] * x[j]
    
    inc %r14
    jmp .loop4_j
    
.loop4_j_done:
    movsd -8(%rbp), %xmm4       # alpha
    mulsd %xmm4, %xmm3          # alpha * sum
    addsd (%r10,%rax,8), %xmm3  # w[i] + alpha * sum
    movsd %xmm3, (%r10,%rax,8)  # w[i] = ...
    
    inc %rax
    jmp .loop4_i
    
.loop4_done:
    mov %rbp, %rsp
    pop %rbp
    ret
