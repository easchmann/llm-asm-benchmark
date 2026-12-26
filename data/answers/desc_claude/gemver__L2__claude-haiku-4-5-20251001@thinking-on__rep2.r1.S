.globl gemver
gemver:
    # Arguments via System V AMD64 ABI:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w (after call)
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load stack arguments (adjusted for 5 pushes = 40 bytes)
    mov 48(%rsp), %r10    # w
    mov 56(%rsp), %r11    # x
    mov 64(%rsp), %r12    # y
    mov 72(%rsp), %r13    # z
    
    # Step 1: A = A + u1 v1^T + u2 v2^T
    xor %rax, %rax        # i = 0
loop1_i:
    cmp %rdi, %rax
    jge step2
    
    movsd (%rdx, %rax, 8), %xmm2   # u1[i]
    movsd (%r8, %rax, 8), %xmm3    # u2[i]
    
    xor %rbx, %rbx        # j = 0
loop1_j:
    cmp %rdi, %rbx
    jge loop1_i_end
    
    # Compute A_idx = i * n + j
    mov %rax, %r14
    imul %rdi, %r14
    add %rbx, %r14
    
    movsd (%rsi, %r14, 8), %xmm4   # A[i*n+j]
    movsd (%rcx, %rbx, 8), %xmm5   # v1[j]
    movsd (%r9, %rbx, 8), %xmm6    # v2[j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7             # u1[i] * v1[j]
    movsd %xmm3, %xmm8
    mulsd %xmm6, %xmm8             # u2[i] * v2[j]
    addsd %xmm8, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%rsi, %r14, 8)
    
    inc %rbx
    jmp loop1_j
    
loop1_i_end:
    inc %rax
    jmp loop1_i

step2:
    # Step 2: x = x + beta A^T y + z
    xor %rax, %rax        # i = 0
loop2_i:
    cmp %rdi, %rax
    jge step3
    
    xorpd %xmm2, %xmm2    # sum = 0
    
    xor %rbx, %rbx        # j = 0
loop2_j:
    cmp %rdi, %rbx
    jge loop2_i_end
    
    # Compute A_idx = j * n + i
    mov %rbx, %r14
    imul %rdi, %r14
    add %rax, %r14
    
    # sum += A[j*n+i] * y[j]
    movsd (%rsi, %r14, 8), %xmm3
    movsd (%r12, %rbx, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rbx
    jmp loop2_j
    
loop2_i_end:
    movsd (%r11, %rax, 8), %xmm3   # x[i]
    movsd (%r13, %rax, 8), %xmm4   # z[i]
    
    mulsd %xmm1, %xmm2             # beta * sum
    addsd %xmm4, %xmm2             # + z[i]
    addsd %xmm2, %xmm3
    
    movsd %xmm3, (%r11, %rax, 8)
    
    inc %rax
    jmp loop2_i

step3:
    # Step 3: w = w + alpha A x
    xor %rax, %rax        # i = 0
loop3_i:
    cmp %rdi, %rax
    jge done
    
    xorpd %xmm2, %xmm2    # sum = 0
    
    xor %rbx, %rbx        # j = 0
loop3_j:
    cmp %rdi, %rbx
    jge loop3_i_end
    
    # Compute A_idx = i * n + j
    mov %rax, %r14
    imul %rdi, %r14
    add %rbx, %r14
    
    # sum += A[i*n+j] * x[j]
    movsd (%rsi, %r14, 8), %xmm3
    movsd (%r11, %rbx, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rbx
    jmp loop3_j
    
loop3_i_end:
    movsd (%r10, %rax, 8), %xmm3   # w[i]
    
    mulsd %xmm0, %xmm2             # alpha * sum
    addsd %xmm2, %xmm3
    
    movsd %xmm3, (%r10, %rax, 8)
    
    inc %rax
    jmp loop3_i

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
