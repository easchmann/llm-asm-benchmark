.globl mm2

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
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save sizes to preserved registers
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    
    # Load remaining arguments from stack
    movq 56(%rsp), %rbx    # B
    movq 64(%rsp), %r10    # C
    movq 72(%rsp), %r11    # D
    
    # Store xmm0 (alpha) and xmm1 (beta) to stack for later use
    subq $32, %rsp
    movsd %xmm0, (%rsp)    # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # First loop: compute tmp = alpha * A * B
    xorq %rax, %rax        # i = 0
    
.loop_i1:
    cmpq %r12, %rax
    jge .done_tmp
    
    xorq %rcx, %rcx        # j = 0
    
.loop_j1:
    cmpq %r13, %rcx
    jge .next_i1
    
    # tmp[i * nj + j] = 0.0
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    pxor %xmm2, %xmm2
    movsd %xmm2, (%r8, %rdx, 8)
    
    xorq %rsi, %rsi        # k = 0
    
.loop_k1:
    cmpq %r14, %rsi
    jge .next_j1
    
    # tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rsi, %rdx
    movsd (%r9, %rdx, 8), %xmm3   # A[i*nk + k]
    
    movq %rsi, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    movsd (%rbx, %rdx, 8), %xmm4  # B[k*nj + j]
    
    mulsd %xmm4, %xmm3
    movsd (%rsp), %xmm5    # alpha
    mulsd %xmm5, %xmm3
    
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    addsd (%r8, %rdx, 8), %xmm3
    movsd %xmm3, (%r8, %rdx, 8)
    
    incq %rsi
    jmp .loop_k1
    
.next_j1:
    incq %rcx
    jmp .loop_j1
    
.next_i1:
    incq %rax
    jmp .loop_i1
    
.done_tmp:
    # Second loop: D = beta*D + tmp*C
    xorq %rax, %rax        # i = 0
    
.loop_i2:
    cmpq %r12, %rax
    jge .done_all
    
    xorq %rcx, %rcx        # j = 0
    
.loop_j2:
    cmpq %r15, %rcx
    jge .next_i2
    
    # D[i*nl + j] *= beta
    movq %rax, %rdx
    imulq %r15, %rdx
    addq %rcx, %rdx
    movsd (%r11, %rdx, 8), %xmm3  # D[i*nl + j]
    movsd 8(%rsp), %xmm5          # beta
    mulsd %xmm5, %xmm3
    
    # Add tmp[i*nj + k] * C[k*nl + j] for k=0..nj-1
    xorq %rsi, %rsi        # k = 0
    
.loop_k2:
    cmpq %r13, %rsi
    jge .finish_j2
    
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rsi, %rdx
    movsd (%r8, %rdx, 8), %xmm6   # tmp[i*nj + k]
    
    movq %rsi, %rdx
    imulq %r15, %rdx
    addq %rcx, %rdx
    movsd (%r10, %rdx, 8), %xmm7  # C[k*nl + j]
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm3
    
    incq %rsi
    jmp .loop_k2
    
.finish_j2:
    movq %rax, %rdx
    imulq %r15, %rdx
    addq %rcx, %rdx
    movsd %xmm3, (%r11, %rdx, 8)
    
    incq %rcx
    jmp .loop_j2
    
.next_i2:
    incq %rax
    jmp .loop_i2
    
.done_all:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
