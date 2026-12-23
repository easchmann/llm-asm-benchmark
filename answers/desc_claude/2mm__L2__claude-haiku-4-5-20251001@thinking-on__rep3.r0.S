.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    sub $0x100, %rsp
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    # Store parameters in non-volatile registers
    mov %rdi, %r12      # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %r14      # r14 = nk
    mov %rcx, %r15      # r15 = nl
    
    # Store floating point parameters
    movsd %xmm0, -48(%rbp)   # save alpha
    movsd %xmm1, -56(%rbp)   # save beta
    
    # Store pointer parameters
    mov %r8, -64(%rbp)  # save tmp
    mov %r9, -72(%rbp)  # save A
    mov 16(%rbp), %rax
    mov %rax, -80(%rbp) # save B
    mov 24(%rbp), %rax
    mov %rax, -88(%rbp) # save C
    mov 32(%rbp), %rax
    mov %rax, -96(%rbp) # save D
    
    # ===== Phase 1: Compute tmp = alpha * A * B =====
    xor %rbx, %rbx      # rbx = i
loop1_i:
    cmp %r12, %rbx
    jge end1_i
    
    xor %r10, %r10      # r10 = j
loop1_j:
    cmp %r13, %r10
    jge end1_j
    
    xorpd %xmm2, %xmm2  # sum = 0
    
    xor %r11, %r11      # r11 = k
loop1_k:
    cmp %r14, %r11
    jge end1_k
    
    # Load A[i*nk+k]
    mov -72(%rbp), %r9
    mov %rbx, %rax
    imul %r14, %rax
    add %r11, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k*nj+j]
    mov -80(%rbp), %r9
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r9,%rax,8), %xmm4
    
    # Accumulate A[i*nk+k] * B[k*nj+j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp loop1_k
    
end1_k:
    # Multiply by alpha and store in tmp[i*nj+j]
    movsd -48(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    mov -64(%rbp), %r9
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm2, (%r9,%rax,8)
    
    inc %r10
    jmp loop1_j
    
end1_j:
    inc %rbx
    jmp loop1_i
    
end1_i:
    
    # ===== Phase 2: Compute D = tmp * C + beta * D =====
    xor %rbx, %rbx      # rbx = i
loop2_i:
    cmp %r12, %rbx
    jge end2_i
    
    xor %r10, %r10      # r10 = l
loop2_l:
    cmp %r15, %r10
    jge end2_l
    
    # Load D[i*nl+l] and multiply by beta
    mov -96(%rbp), %r9
    mov %rbx, %rax
    imul %r15, %rax
    add %r10, %rax
    movsd (%r9,%rax,8), %xmm2
    movsd -56(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    # Accumulate tmp[i*nj+j] * C[j*nl+l]
    xor %r11, %r11      # r11 = j
loop2_j:
    cmp %r13, %r11
    jge end2_j
    
    # Load tmp[i*nj+j]
    mov -64(%rbp), %r9
    mov %rbx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load C[j*nl+l]
    mov -88(%rbp), %r9
    mov %r11, %rax
    imul %r15, %rax
    add %r10, %rax
    movsd (%r9,%rax,8), %xmm4
    
    # Accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp loop2_j
    
end2_j:
    # Store D[i*nl+l]
    mov -96(%rbp), %r9
    mov %rbx, %rax
    imul %r15, %rax
    add %r10, %rax
    movsd %xmm2, (%r9,%rax,8)
    
    inc %r10
    jmp loop2_l
    
end2_l:
    inc %rbx
    jmp loop2_i
    
end2_i:
    
    # Restore registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    
    mov %rbp, %rsp
    pop %rbp
    ret
