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
    
    # Save arguments to preserved registers
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    
    # Load remaining arguments from stack
    # After 6 pushes (rbp, rbx, r12, r13, r14, r15), rsp is offset by 48 bytes
    movq 56(%rsp), %rbx    # B
    movq 64(%rsp), %r10    # C
    movq 72(%rsp), %r11    # D
    
    # Store xmm0 (alpha) and xmm1 (beta) to stack for later use
    subq $32, %rsp
    movsd %xmm0, (%rsp)    # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # First loop: compute tmp = alpha * A * B
    xorq %r3, %r3          # i = 0
    
.loop_i1:
    cmpq %r12, %r3
    jge .done_tmp
    
    xorq %r4, %r4          # j = 0
    
.loop_j1:
    cmpq %r13, %r4
    jge .next_i1
    
    # tmp[i * nj + j] = 0.0
    movq %r3, %rax
    imulq %r13, %rax
    addq %r4, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%r8, %rax, 8)
    
    xorq %r5, %r5          # k = 0
    
.loop_k1:
    cmpq %r14, %r5
    jge .next_j1
    
    # tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    movq %r3, %rax
    imulq %r14, %rax
    addq %r5, %rax
    movsd (%r9, %rax, 8), %xmm3   # A[i*nk + k]
    
    movq %r5, %rax
    imulq %r13, %rax
    addq %r4, %rax
    movsd (%rbx, %rax, 8), %xmm4  # B[k*nj + j]
    
    mulsd %xmm4, %xmm3
    movsd (%rsp), %xmm5    # alpha
    mulsd %xmm5, %xmm3
    
    movq %r3, %rax
    imulq %r13, %rax
    addq %r4, %rax
    addsd (%r8, %rax, 8), %xmm3
    movsd %xmm3, (%r8, %rax, 8)
    
    incq %r5
    jmp .loop_k1
    
.next_j1:
    incq %r4
    jmp .loop_j1
    
.next_i1:
    incq %r3
    jmp .loop_i1
    
.done_tmp:
    # Second loop: D = beta*D + tmp*C
    xorq %r3, %r3          # i = 0
    
.loop_i2:
    cmpq %r12, %r3
    jge .done_all
    
    xorq %r4, %r4          # j = 0
    
.loop_j2:
    cmpq %r15, %r4
    jge .next_i2
    
    # D[i*nl + j] *= beta
    movq %r3, %rax
    imulq %r15, %rax
    addq %r4, %rax
    movsd (%r11, %rax, 8), %xmm3  # D[i*nl + j]
    movsd 8(%rsp), %xmm5          # beta
    mulsd %xmm5, %xmm3
    
    # Add tmp[i*nj + k] * C[k*nl + j] for k=0..nj-1
    xorq %r5, %r5          # k = 0
    
.loop_k2:
    cmpq %r13, %r5
    jge .finish_j2
    
    movq %r3, %rax
    imulq %r13, %rax
    addq %r5, %rax
    movsd (%r8, %rax, 8), %xmm6   # tmp[i*nj + k]
    
    movq %r5, %rax
    imulq %r15, %rax
    addq %r4, %rax
    movsd (%r10, %rax, 8), %xmm7  # C[k*nl + j]
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm3
    
    incq %r5
    jmp .loop_k2
    
.finish_j2:
    movq %r3, %rax
    imulq %r15, %rax
    addq %r4, %rax
    movsd %xmm3, (%r11, %rax, 8)
    
    incq %r4
    jmp .loop_j2
    
.next_i2:
    incq %r3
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
