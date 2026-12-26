.globl gemver

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save callee-saved registers we use
    # Parameters:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # 16(rbp) = w
    # 24(rbp) = x
    # 32(rbp) = y
    # 40(rbp) = z
    
    movsd %xmm0, -8(%rbp)          # alpha
    movsd %xmm1, -16(%rbp)         # beta
    
    mov %rdi, %r12                 # n
    mov %rsi, %r13                 # A
    mov %rdx, %r14                 # u1
    mov %rcx, %r15                 # v1
    
    mov 16(%rbp), %rbx             # w
    mov 24(%rbp), %r10             # x
    mov 32(%rbp), %r11             # y
    
    # Step 1: A += u1 * v1^T
    xor %rax, %rax
.loop1_i:
    cmp %r12, %rax
    jge .loop1_done
    
    movsd (%r14,%rax,8), %xmm2     # u1[i]
    xor %rcx, %rcx                 # j = 0
    
.loop1_j:
    cmp %r12, %rcx
    jge .loop1_i_next
    
    mov %rax, %rdx
    imul %r12, %rdx                # i*n
    add %rcx, %rdx                 # i*n + j
    
    movsd (%r15,%rcx,8), %xmm3     # v1[j]
    mulsd %xmm2, %xmm3
    addsd (%r13,%rdx,8), %xmm3
    movsd %xmm3, (%r13,%rdx,8)
    
    inc %rcx
    jmp .loop1_j
    
.loop1_i_next:
    inc %rax
    jmp .loop1_i
    
.loop1_done:
    # Step 2: A += u2 * v2^T
    mov %r8, %r14                  # u2
    mov %r9, %r15                  # v2
    xor %rax, %rax
.loop2_i:
    cmp %r12, %rax
    jge .loop2_done
    
    movsd (%r14,%rax,8), %xmm2     # u2[i]
    xor %rcx, %rcx
    
.loop2_j:
    cmp %r12, %rcx
    jge .loop2_i_next
    
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx
    
    movsd (%r15,%rcx,8), %xmm3     # v2[j]
    mulsd %xmm2, %xmm3
    addsd (%r13,%rdx,8), %xmm3
    movsd %xmm3, (%r13,%rdx,8)
    
    inc %rcx
    jmp .loop2_j
    
.loop2_i_next:
    inc %rax
    jmp .loop2_i
    
.loop2_done:
    # Step 3: x += beta * A^T * y + z
    mov 40(%rbp), %r14             # z
    xor %rax, %rax
.loop3_i:
    cmp %r12, %rax
    jge .loop3_done
    
    xorpd %xmm3, %xmm3
    xor %rcx, %rcx
    
.loop3_j:
    cmp %r12, %rcx
    jge .loop3_j_done
    
    mov %rcx, %rdx
    imul %r12, %rdx
    add %rax, %rdx
    
    movsd (%r13,%rdx,8), %xmm4     # A[j*n+i]
    movsd (%r11,%rcx,8), %xmm5     # y[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rcx
    jmp .loop3_j
    
.loop3_j_done:
    movsd -16(%rbp), %xmm4         # beta
    mulsd %xmm4, %xmm3
    movsd (%r14,%rax,8), %xmm5     # z[i]
    addsd %xmm5, %xmm3
    addsd (%r10,%rax,8), %xmm3     # x[i]
    movsd %xmm3, (%r10,%rax,8)
    
    inc %rax
    jmp .loop3_i
    
.loop3_done:
    # Step 4: w += alpha * A * x
    xor %rax, %rax
.loop4_i:
    cmp %r12, %rax
    jge .loop4_done
    
    xorpd %xmm3, %xmm3
    xor %rcx, %rcx
    
.loop4_j:
    cmp %r12, %rcx
    jge .loop4_j_done
    
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx
    
    movsd (%r13,%rdx,8), %xmm4     # A[i*n+j]
    movsd (%r10,%rcx,8), %xmm5     # x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rcx
    jmp .loop4_j
    
.loop4_j_done:
    movsd -8(%rbp), %xmm4          # alpha
    mulsd %xmm4, %xmm3
    addsd (%rbx,%rax,8), %xmm3     # w[i]
    movsd %xmm3, (%rbx,%rax,8)
    
    inc %rax
    jmp .loop4_i
    
.loop4_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
