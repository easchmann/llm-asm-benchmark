.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # r8: tmp pointer
    # r9: A pointer
    # stack+8: B pointer
    # stack+16: C pointer
    # stack+24: D pointer

    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = nl
    mov %r8, %rbx         # rbx = tmp pointer
    movsd %xmm0, -8(%rbp) # save alpha
    movsd %xmm1, -16(%rbp) # save beta
    
    # Load pointers from stack
    mov 16(%rbp), %r8     # r8 = B pointer
    mov 24(%rbp), %r10    # r10 = C pointer
    mov 32(%rbp), %r11    # r11 = D pointer
    # r9 already has A pointer

    # Step 1: Compute tmp = alpha * A * B
    # tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]
    
    xor %rax, %rax        # rax = i
.loop_i_ab:
    cmp %r12, %rax
    jge .done_ab
    
    xor %rcx, %rcx        # rcx = j
.loop_j_ab:
    cmp %r13, %rcx
    jge .next_i_ab
    
    pxor %xmm2, %xmm2    # xmm2 = 0.0 (accumulator)
    xor %rsi, %rsi        # rsi = k
.loop_k_ab:
    cmp %r14, %rsi
    jge .accum_ab
    
    # tmp[i,j] += A[i,k] * B[k,j]
    # A[i,k] at offset (i*nk + k)*8
    mov %rax, %rdx
    imul %r14, %rdx
    add %rsi, %rdx
    movsd (%r9, %rdx, 8), %xmm3
    
    # B[k,j] at offset (k*nj + j)*8
    mov %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r8, %rdx, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rsi
    jmp .loop_k_ab
    
.accum_ab:
    movsd -8(%rbp), %xmm3  # load alpha
    mulsd %xmm3, %xmm2
    
    # tmp[i,j] at offset (i*nj + j)*8
    mov %rax, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd %xmm2, (%rbx, %rdx, 8)
    
    inc %rcx
    jmp .loop_j_ab
    
.next_i_ab:
    inc %rax
    jmp .loop_i_ab
    
.done_ab:
    # Step 2: Compute D = tmp * C + beta * D
    xor %rax, %rax        # rax = i
.loop_i_cd:
    cmp %r12, %rax
    jge .done_cd
    
    xor %rcx, %rcx        # rcx = l
.loop_l_cd:
    cmp %r15, %rcx
    jge .next_i_cd
    
    pxor %xmm2, %xmm2    # xmm2 = 0.0 (accumulator)
    xor %rsi, %rsi        # rsi = j
.loop_j_cd:
    cmp %r13, %rsi
    jge .accum_cd
    
    # D[i,l] += tmp[i,j] * C[j,l]
    # tmp[i,j] at offset (i*nj + j)*8
    mov %rax, %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    movsd (%rbx, %rdx, 8), %xmm3
    
    # C[j,l] at offset (j*nl + l)*8
    mov %rsi, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    movsd (%r10, %rdx, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rsi
    jmp .loop_j_cd
    
.accum_cd:
    # D[i,l] at offset (i*nl + l)*8
    mov %rax, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    
    # Load current D[i,l], multiply by beta
    movsd (%r11, %rdx, 8), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    # Add to tmp*C result
    addsd %xmm3, %xmm2
    
    # Store back
    movsd %xmm2, (%r11, %rdx, 8)
    
    inc %rcx
    jmp .loop_l_cd
    
.next_i_cd:
    inc %rax
    jmp .loop_i_cd
    
.done_cd:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
