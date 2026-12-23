.text
.globl mm2

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    
    # Save pointers in callee-saved registers
    mov %r8, %r12               # r12 = tmp
    mov %r9, %r13               # r13 = A
    mov 16(%rbp), %r14          # r14 = B
    mov 24(%rbp), %r15          # r15 = C
    mov 32(%rbp), %rbx          # rbx = D
    
    # Save scalar parameters
    movsd %xmm0, %xmm4          # xmm4 = alpha
    movsd %xmm1, %xmm5          # xmm5 = beta
    
    # Step 1: Compute tmp = alpha * (A * B)
    xor %r8, %r8                # i = 0
.L1_i:
    cmp %rdi, %r8
    jge .L1_i_end
    
    xor %r9, %r9                # j = 0
.L1_j:
    cmp %rsi, %r9
    jge .L1_j_end
    
    pxor %xmm2, %xmm2           # sum = 0
    xor %r10, %r10              # k = 0
    
.L1_k:
    cmp %rdx, %r10
    jge .L1_k_end
    
    # Load A[i*nk + k]
    mov %r8, %rax
    imul %rdx, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Load B[k*nj + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    # sum += A[i*nk + k] * B[k*nj + j]
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    
    inc %r10
    jmp .L1_k
    
.L1_k_end:
    # tmp[i*nj + j] = alpha * sum
    mulsd %xmm4, %xmm2
    
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r9
    jmp .L1_j
    
.L1_j_end:
    inc %r8
    jmp .L1_i
    
.L1_i_end:
    
    # Step 2: D = beta*D + (tmp * C)
    xor %r8, %r8                # i = 0
.L2_i:
    cmp %rdi, %r8
    jge .L2_i_end
    
    xor %r9, %r9                # l = 0
.L2_l:
    cmp %rcx, %r9
    jge .L2_l_end
    
    # Load and scale D[i*nl + l]
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    movsd (%rbx, %rax, 8), %xmm0
    mulsd %xmm5, %xmm0
    
    pxor %xmm2, %xmm2           # sum = 0
    xor %r10, %r10              # j = 0
    
.L2_j:
    cmp %rsi, %r10
    jge .L2_j_end
    
    # Load tmp[i*nj + j]
    mov %r8, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%r12, %rax, 8), %xmm1
    
    # Load C[j*nl + l]
    mov %r10, %rax
    imul %rcx, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm3
    
    # sum += tmp[i*nj + j] * C[j*nl + l]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    
    inc %r10
    jmp .L2_j
    
.L2_j_end:
    # D[i*nl + l] = beta*D[i*nl + l] + sum
    addsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    movsd %xmm0, (%rbx, %rax, 8)
    
    inc %r9
    jmp .L2_l
    
.L2_l_end:
    inc %r8
    jmp .L2_i
    
.L2_i_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
