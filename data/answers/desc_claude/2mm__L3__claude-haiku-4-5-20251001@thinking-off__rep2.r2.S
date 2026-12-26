.globl mm2
.type mm2, @function

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rsp+8] = B
    # [rsp+16] = C
    # [rsp+24] = D
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Now rsp is 16-byte aligned (8 bytes for return address already added by call)
    # Adjust for local variables
    sub $32, %rsp
    
    # Save scalars and pointers in local storage
    mov %rdi, %r12           # ni
    mov %rsi, %r13           # nj
    mov %rdx, %r14           # nk
    mov %rcx, %r15           # nl
    mov %r8, %rbx            # tmp
    movsd %xmm0, -8(%rbp)    # alpha
    movsd %xmm1, -16(%rbp)   # beta
    mov %r9, -24(%rbp)       # A
    mov 16(%rbp), %r10       # B
    mov %r10, -32(%rbp)
    mov 24(%rbp), %r10       # C
    mov %r10, -40(%rbp)
    mov 32(%rbp), %r10       # D
    mov %r10, -48(%rbp)
    
    # First compute tmp = alpha * A * B
    # tmp[i,j] = alpha * sum_k(A[i,k] * B[k,j])
    
    xor %r10, %r10           # i = 0
.L_i_loop:
    cmp %r12, %r10
    jge .L_i_done
    
    xor %r11, %r11           # j = 0
.L_j_loop:
    cmp %r13, %r11
    jge .L_j_next_i
    
    # Compute tmp[i,j]
    movsd -8(%rbp), %xmm0    # alpha
    xorpd %xmm2, %xmm2       # accumulator = 0
    
    xor %rcx, %rcx           # k = 0
.L_k_loop:
    cmp %r14, %rcx
    jge .L_k_done
    
    # A[i,k] at offset i*nk + k
    mov -24(%rbp), %rax      # A
    mov %r10, %rdx
    imul %r14, %rdx
    add %rcx, %rdx
    movsd (%rax,%rdx,8), %xmm3
    
    # B[k,j] at offset k*nj + j
    mov -32(%rbp), %rax      # B
    mov %rcx, %rdx
    imul %r13, %rdx
    add %r11, %rdx
    movsd (%rax,%rdx,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .L_k_loop
    
.L_k_done:
    mulsd %xmm0, %xmm2       # multiply by alpha
    
    # Store in tmp[i,j] at offset i*nj + j
    mov %r10, %rdx
    imul %r13, %rdx
    add %r11, %rdx
    movsd %xmm2, (%rbx,%rdx,8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_next_i:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    # Now compute D = beta * D + tmp * C
    # D[i,l] = beta * D[i,l] + sum_j(tmp[i,j] * C[j,l])
    
    xor %r10, %r10           # i = 0
.L_i_loop2:
    cmp %r12, %r10
    jge .L_done
    
    xor %r11, %r11           # l = 0
.L_l_loop:
    cmp %r15, %r11
    jge .L_l_next_i
    
    # Load D[i,l]
    mov -48(%rbp), %rax      # D
    mov %r10, %rdx
    imul %r15, %rdx
    add %r11, %rdx
    movsd (%rax,%rdx,8), %xmm0
    
    # Scale by beta
    movsd -16(%rbp), %xmm1   # beta
    mulsd %xmm1, %xmm0
    
    # Accumulate tmp[i,j] * C[j,l]
    xor %rcx, %rcx           # j = 0
.L_j_loop2:
    cmp %r13, %rcx
    jge .L_j_done2
    
    # tmp[i,j] at offset i*nj + j
    mov %r10, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    
    # C[j,l] at offset j*nl + l
    mov -40(%rbp), %rax      # C
    mov %rcx, %rdx
    imul %r15, %rdx
    add %r11, %rdx
    movsd (%rax,%rdx,8), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    jmp .L_j_loop2
    
.L_j_done2:
    # Store back D[i,l]
    mov -48(%rbp), %rax      # D
    mov %r10, %rdx
    imul %r15, %rdx
    add %r11, %rdx
    movsd %xmm0, (%rax,%rdx,8)
    
    inc %r11
    jmp .L_l_loop
    
.L_l_next_i:
    inc %r10
    jmp .L_i_loop2
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
