.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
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
    
    # Save arguments
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    movsd %xmm0, -8(%rsp)
    sub $8, %rsp
    movsd -8(%rsp), %xmm0 # xmm0 = alpha
    movsd %xmm1, -16(%rsp)
    movsd -16(%rsp), %xmm1 # xmm1 = beta
    
    # Save pointers
    mov %rcx, %r15        # r15 = C
    # r8 = A (already in r8)
    # r9 = B (already in r9)
    
    xor %rbx, %rbx        # rbx = i loop counter
    
.loop_i:
    cmp %r12, %rbx
    jge .end_i
    
    # Scale C[i][*] by beta
    xor %r10, %r10        # r10 = j loop counter
    
.loop_j_scale:
    cmp %r13, %r10
    jge .end_j_scale
    
    # C[i*nj + j] *= beta
    mov %rbx, %rax
    imul %r13, %rax       # rax = i * nj
    add %r10, %rax        # rax = i * nj + j
    movsd (%r15, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_j_scale
    
.end_j_scale:
    
    # Main computation loop for row i
    xor %r11, %r11        # r11 = k loop counter
    
.loop_k:
    cmp %r14, %r11
    jge .end_k
    
    # Load A[i][k]
    mov %rbx, %rax
    imul %r14, %rax       # rax = i * nk
    add %r11, %rax        # rax = i * nk + k
    movsd (%r8, %rax, 8), %xmm2  # xmm2 = A[i][k]
    mulsd %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    
    xor %r10, %r10        # r10 = j loop counter
    
.loop_j_gemm:
    cmp %r13, %r10
    jge .end_j_gemm
    
    # C[i][j] += alpha * A[i][k] * B[k][j]
    mov %r11, %rax
    imul %r13, %rax       # rax = k * nj
    add %r10, %rax        # rax = k * nj + j
    movsd (%r9, %rax, 8), %xmm3  # xmm3 = B[k][j]
    mulsd %xmm2, %xmm3   # xmm3 = alpha * A[i][k] * B[k][j]
    
    mov %rbx, %rax
    imul %r13, %rax       # rax = i * nj
    add %r10, %rax        # rax = i * nj + j
    movsd (%r15, %rax, 8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_j_gemm
    
.end_j_gemm:
    
    inc %r11
    jmp .loop_k
    
.end_k:
    
    inc %rbx
    jmp .loop_i
    
.end_i:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
