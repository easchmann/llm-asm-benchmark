.globl gemver
.type gemver, @function
gemver:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    
    # Load extra arguments from stack
    movq 48(%rsp), %r10      # r10 = w
    movq 56(%rsp), %r11      # r11 = x
    movq 64(%rsp), %r12      # r12 = y
    movq 72(%rsp), %r13      # r13 = z
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %rax, %rax          # rax = i
.s1_i:
    cmpq %rdi, %rax
    jge .s1_done
    
    movsd (%rdx, %rax, 8), %xmm2   # xmm2 = u1[i]
    movsd (%r8, %rax, 8), %xmm3    # xmm3 = u2[i]
    
    xorq %rbx, %rbx          # rbx = j
.s1_j:
    cmpq %rdi, %rbx
    jge .s1_i_next
    
    # Calculate offset: (i*n + j)*8
    movq %rax, %r14
    imulq %rdi, %r14
    addq %rbx, %r14
    shlq $3, %r14
    
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd (%rsi, %r14), %xmm4
    movsd (%rcx, %rbx, 8), %xmm5
    movsd (%r9, %rbx, 8), %xmm6
    
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    
    movsd %xmm4, (%rsi, %r14)
    
    incq %rbx
    jmp .s1_j
    
.s1_i_next:
    incq %rax
    jmp .s1_i
    
.s1_done:
    
    # Step 2: x = x + beta*A^T*y + z
    xorq %rax, %rax          # rax = i
.s2_i:
    cmpq %rdi, %rax
    jge .s2_done
    
    # sum = sum_j(A[j*n + i] * y[j])
    pxor %xmm2, %xmm2
    xorq %rbx, %rbx          # rbx = j
.s2_j:
    cmpq %rdi, %rbx
    jge .s2_j_end
    
    # Calculate offset: (j*n + i)*8
    movq %rbx, %r14
    imulq %rdi, %r14
    addq %rax, %r14
    shlq $3, %r14
    
    # sum += A[j*n + i] * y[j]
    movsd (%rsi, %r14), %xmm4
    movsd (%r12, %rbx, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    incq %rbx
    jmp .s2_j
    
.s2_j_end:
    # x[i] += beta*sum + z[i]
    mulsd %xmm1, %xmm2
    movsd (%r13, %rax, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd (%r11, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11, %rax, 8)
    
    incq %rax
    jmp .s2_i
    
.s2_done:
    
    # Step 3: w = w + alpha*A*x
    xorq %rax, %rax          # rax = i
.s3_i:
    cmpq %rdi, %rax
    jge .s3_done
    
    # sum = sum_j(A[i*n + j] * x[j])
    pxor %xmm2, %xmm2
    xorq %rbx, %rbx          # rbx = j
.s3_j:
    cmpq %rdi, %rbx
    jge .s3_j_end
    
    # Calculate offset: (i*n + j)*8
    movq %rax, %r14
    imulq %rdi, %r14
    addq %rbx, %r14
    shlq $3, %r14
    
    # sum += A[i*n + j] * x[j]
    movsd (%rsi, %r14), %xmm4
    movsd (%r11, %rbx, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    incq %rbx
    jmp .s3_j
    
.s3_j_end:
    # w[i] += alpha*sum
    mulsd %xmm0, %xmm2
    movsd (%r10, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10, %rax, 8)
    
    incq %rax
    jmp .s3_i
    
.s3_done:
    
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
