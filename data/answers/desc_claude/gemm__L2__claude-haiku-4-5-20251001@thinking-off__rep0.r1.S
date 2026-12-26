.globl gemm

gemm:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rcx = C
    # r8 = A
    # r9 = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp          # Allocate space for alpha and beta
    
    # Save parameters
    mov %rdi, %r12         # r12 = ni
    mov %rsi, %r13         # r13 = nj
    mov %rdx, %r14         # r14 = nk
    movsd %xmm0, -48(%rbp) # save alpha at -48(%rbp)
    movsd %xmm1, -40(%rbp) # save beta at -40(%rbp)
    mov %rcx, %r15         # r15 = C
    mov %r8, %rbx          # rbx = A
    mov %r9, %r10          # r10 = B
    
    xor %r11, %r11         # r11 = i counter
    
.loop_i:
    cmp %r12, %r11
    jge .done
    
    xor %rcx, %rcx         # rcx = j counter
    
.loop_j:
    cmp %r13, %rcx
    jge .next_i
    
    # Compute C[i,j] = alpha * sum(A[i,k] * B[k,j]) + beta * C[i,j]
    
    # Load C[i,j]
    mov %r11, %rdx
    imul %r13, %rdx        # rdx = i * nj
    add %rcx, %rdx         # rdx = i*nj + j
    movsd (%r15,%rdx,8), %xmm2  # xmm2 = C[i,j]
    
    # Compute sum(A[i,k] * B[k,j])
    xorpd %xmm4, %xmm4     # xmm4 = 0.0 (accumulator)
    xor %rdx, %rdx         # rdx = k counter
    
.loop_k:
    cmp %r14, %rdx
    jge .sum_done
    
    # Load A[i,k]
    mov %r11, %rax
    imul %r14, %rax        # rax = i * nk
    add %rdx, %rax         # rax = i*nk + k
    movsd (%rbx,%rax,8), %xmm5  # xmm5 = A[i,k]
    
    # Load B[k,j]
    mov %rdx, %rax
    imul %r13, %rax        # rax = k * nj
    add %rcx, %rax         # rax = k*nj + j
    movsd (%r10,%rax,8), %xmm6  # xmm6 = B[k,j]
    
    # Accumulate A[i,k] * B[k,j]
    mulsd %xmm6, %xmm5     # xmm5 = A[i,k] * B[k,j]
    addsd %xmm5, %xmm4     # xmm4 += A[i,k] * B[k,j]
    
    inc %rdx
    jmp .loop_k
    
.sum_done:
    # Multiply sum by alpha
    movsd -48(%rbp), %xmm3 # xmm3 = alpha
    mulsd %xmm3, %xmm4     # xmm4 = alpha * sum
    
    # Multiply C[i,j] by beta and add
    movsd -40(%rbp), %xmm3 # xmm3 = beta
    mulsd %xmm3, %xmm2     # xmm2 = beta * C[i,j]
    addsd %xmm2, %xmm4     # xmm4 = alpha*sum + beta*C[i,j]
    
    # Store result in C[i,j]
    mov %r11, %rdx
    imul %r13, %rdx        # rdx = i * nj
    add %rcx, %rdx         # rdx = i*nj + j
    movsd %xmm4, (%r15,%rdx,8)  # C[i,j] = result
    
    inc %rcx
    jmp .loop_j
    
.next_i:
    inc %r11
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
