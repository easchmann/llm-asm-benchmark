.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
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
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp        # Allocate space for local variables and maintain alignment
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rdx, %r14       # r14 = nk
    mov %rcx, %r15       # r15 = C
    # r8 = A (already in r8)
    # r9 = B (already in r9)
    
    # Save xmm0 and xmm1 to stack
    movsd %xmm0, (%rsp)  # Save alpha at rsp+0
    movsd %xmm1, 8(%rsp) # Save beta at rsp+8
    
    xor %rbx, %rbx       # rbx = i (loop counter)
    
.loop_i:
    cmp %r12, %rbx
    jge .end_i
    
    # Inner loop: for each column j
    xor %r10, %r10       # r10 = j (loop counter)
    
.loop_j_scale:
    cmp %r13, %r10
    jge .end_j_scale
    
    # C[i*nj + j] *= beta
    mov %rbx, %rax
    imul %r13, %rax      # rax = i * nj
    add %r10, %rax       # rax = i * nj + j
    
    movsd (%r15, %rax, 8), %xmm2   # Load C[i][j]
    movsd 8(%rsp), %xmm1           # Load beta
    mulsd %xmm1, %xmm2             # C[i][j] *= beta
    movsd %xmm2, (%r15, %rax, 8)   # Store C[i][j]
    
    inc %r10
    jmp .loop_j_scale
    
.end_j_scale:
    
    # k loop: for each k from 0 to nk-1
    xor %r11, %r11       # r11 = k (loop counter)
    
.loop_k:
    cmp %r14, %r11
    jge .end_k
    
    # Load A[i][k] and multiply by alpha
    mov %rbx, %rax
    imul %r14, %rax      # rax = i * nk
    add %r11, %rax       # rax = i * nk + k
    
    movsd (%r8, %rax, 8), %xmm2    # Load A[i][k]
    movsd (%rsp), %xmm0            # Load alpha
    mulsd %xmm0, %xmm2             # xmm2 = alpha * A[i][k]
    
    # For each column j
    xor %r10, %r10       # r10 = j (loop counter)
    
.loop_j_gemm:
    cmp %r13, %r10
    jge .end_j_gemm
    
    # C[i][j] += alpha * A[i][k] * B[k][j]
    mov %r11, %rax
    imul %r13, %rax      # rax = k * nj
    add %r10, %rax       # rax = k * nj + j
    
    movsd (%r9, %rax, 8), %xmm3    # Load B[k][j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4             # xmm4 = alpha * A[i][k] * B[k][j]
    
    mov %rbx, %rax
    imul %r13, %rax      # rax = i * nj
    add %r10, %rax       # rax = i * nj + j
    
    movsd (%r15, %rax, 8), %xmm5   # Load C[i][j]
    addsd %xmm4, %xmm5             # C[i][j] += product
    movsd %xmm5, (%r15, %rax, 8)   # Store C[i][j]
    
    inc %r10
    jmp .loop_j_gemm
    
.end_j_gemm:
    
    inc %r11
    jmp .loop_k
    
.end_k:
    
    inc %rbx
    jmp .loop_i
    
.end_i:
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
