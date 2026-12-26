.globl gemm
.p2align 4

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # r9 = C
    # [rsp+8] = A, [rsp+16] = B (after return address)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov %rdi, %r10        # r10 = ni
    mov %rsi, %r11        # r11 = nj
    mov %rdx, %r12        # r12 = nk
    mov %r9, %r15         # r15 = C
    movsd %xmm0, 8(%rsp)  # save alpha at 8(%rsp)
    movsd %xmm1, 0(%rsp)  # save beta at 0(%rsp)
    
    mov 32(%rsp), %r13    # r13 = A (32 = 5*8 for pushes + 8 for return address - 16 for sub)
    mov 40(%rsp), %r14    # r14 = B
    
    # Check for zero dimensions
    test %r10, %r10
    jz .gemm_done
    test %r11, %r11
    jz .gemm_done
    
    # Main loop over i (rows of C)
    xor %rax, %rax        # rax = i
    
.gemm_loop_i:
    cmp %rax, %r10
    jge .gemm_done
    
    # First, scale C[i][*] by beta
    movsd 0(%rsp), %xmm1  # xmm1 = beta
    
    xor %rcx, %rcx        # rcx = j
    
.gemm_beta_loop:
    cmp %rcx, %r11
    jge .gemm_beta_done
    
    # C[i*nj + j] *= beta
    mov %rax, %rbx
    imul %r11, %rbx       # rbx = i * nj
    add %rcx, %rbx        # rbx = i * nj + j
    shl $3, %rbx          # rbx = byte offset
    
    movsd (%r15, %rbx), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rbx)
    
    add $1, %rcx
    jmp .gemm_beta_loop
    
.gemm_beta_done:
    # Now accumulate alpha * A[i][k] * B[k][*] for all k
    test %r12, %r12
    jz .gemm_next_i
    
    xor %rcx, %rcx        # rcx = k
    movsd 8(%rsp), %xmm0  # xmm0 = alpha
    
.gemm_loop_k:
    cmp %rcx, %r12
    jge .gemm_next_i
    
    # Load A[i][k]
    mov %rax, %rbx
    imul %r12, %rbx       # rbx = i * nk
    add %rcx, %rbx        # rbx = i * nk + k
    shl $3, %rbx          # rbx = byte offset
    movsd (%r13, %rbx), %xmm2  # xmm2 = A[i][k]
    mulsd %xmm0, %xmm2         # xmm2 = alpha * A[i][k]
    
    # Accumulate for all j
    xor %r8, %r8          # r8 = j
    
.gemm_loop_j:
    cmp %r8, %r11
    jge .gemm_loop_k_next
    
    # Load B[k][j]
    mov %rcx, %rbx
    imul %r11, %rbx       # rbx = k * nj
    add %r8, %rbx         # rbx = k * nj + j
    shl $3, %rbx          # rbx = byte offset
    movsd (%r14, %rbx), %xmm3  # xmm3 = B[k][j]
    
    # Compute alpha*A[i][k]*B[k][j]
    movaps %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    # Add to C[i][j]
    mov %rax, %rbx
    imul %r11, %rbx       # rbx = i * nj
    add %r8, %rbx         # rbx = i * nj + j
    shl $3, %rbx          # rbx = byte offset
    
    addsd (%r15, %rbx), %xmm4
    movsd %xmm4, (%r15, %rbx)
    
    add $1, %r8
    jmp .gemm_loop_j
    
.gemm_loop_k_next:
    add $1, %rcx
    jmp .gemm_loop_k
    
.gemm_next_i:
    add $1, %rax
    jmp .gemm_loop_i

.gemm_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
