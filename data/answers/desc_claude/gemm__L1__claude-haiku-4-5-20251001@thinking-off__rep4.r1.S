.globl gemm
.p2align 4

gemm:
    # System V x86-64 calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = alpha (but doubles come in xmm0), r8 = beta (xmm1)
    # r9 = C, [rsp+8] = A, [rsp+16] = B
    
    # Actually, for this signature with doubles:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha (double), xmm1 = beta (double)
    # r9 = C, [rsp+8] = A, [rsp+16] = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Save arguments in callee-saved registers
    mov %rdi, %r10        # r10 = ni
    mov %rsi, %r11        # r11 = nj
    mov %rdx, %r12        # r12 = nk
    mov %r9, %r15         # r15 = C
    movsd %xmm0, -8(%rsp) # save alpha on stack
    movsd %xmm1, -16(%rsp) # save beta on stack
    
    mov 32(%rsp), %r13    # r13 = A
    mov 40(%rsp), %r14    # r14 = B
    
    # Check for zero dimensions
    test %r10, %r10
    jz .gemm_done
    test %r11, %r11
    jz .gemm_done
    test %r12, %r12
    jz .gemm_beta_only
    
    # Main loop over i (rows of C)
    xor %rax, %rax        # rax = i
    
.gemm_loop_i:
    cmp %rax, %r10
    jge .gemm_done
    
    # Scale C[i][*] by beta
    mov %rax, %rbx
    imul %r11, %rbx       # rbx = i * nj
    shl $3, %rbx          # rbx = i * nj * 8 (byte offset)
    
    movsd -16(%rsp), %xmm1 # reload beta
    
    xor %rcx, %rcx        # rcx = j
    
.gemm_beta_loop:
    cmp %rcx, %r11
    jle .gemm_beta_done
    
    movsd (%r15, %rbx, 1), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rbx, 1)
    
    add $8, %rbx
    add $1, %rcx
    jmp .gemm_beta_loop
    
.gemm_beta_done:
    # Now accumulate alpha * A[i][k] * B[k][*] for all k
    xor %rcx, %rcx        # rcx = k
    movsd -8(%rsp), %xmm0 # reload alpha
    
.gemm_loop_k:
    cmp %rcx, %r12
    jge .gemm_next_i
    
    # Load A[i][k]
    mov %rax, %rbx
    imul %r12, %rbx       # rbx = i * nk
    add %rcx, %rbx        # rbx = i * nk + k
    movsd (%r13, %rbx, 8), %xmm2  # xmm2 = A[i][k]
    mulsd %xmm0, %xmm2            # xmm2 = alpha * A[i][k]
    
    # Accumulate for all j
    xor %r8, %r8          # r8 = j
    
.gemm_loop_j:
    cmp %r8, %r11
    jge .gemm_loop_k_end
    
    # C[i][j] += alpha * A[i][k] * B[k][j]
    mov %rcx, %rbx
    imul %r11, %rbx       # rbx = k * nj
    add %r8, %rbx         # rbx = k * nj + j
    
    movsd (%r14, %rbx, 8), %xmm3  # xmm3 = B[k][j]
    mulsd %xmm2, %xmm3            # xmm3 = alpha*A[i][k]*B[k][j]
    
    mov %rax, %rbx
    imul %r11, %rbx       # rbx = i * nj
    add %r8, %rbx         # rbx = i*nj + j
    
    addsd (%r15, %rbx, 8), %xmm3
    movsd %xmm3, (%r15, %rbx, 8)
    
    add $1, %r8
    jmp .gemm_loop_j
    
.gemm_loop_k_end:
    add $1, %rcx
    jmp .gemm_loop_k
    
.gemm_next_i:
    add $1, %rax
    jmp .gemm_loop_i

.gemm_beta_only:
    # Just scale C by beta when nk == 0
    xor %rax, %rax        # rax = i
    movsd -16(%rsp), %xmm1 # reload beta
    
.gemm_beta_only_i:
    cmp %rax, %r10
    jge .gemm_done
    
    mov %rax, %rbx
    imul %r11, %rbx
    shl $3, %rbx
    
    xor %rcx, %rcx
    
.gemm_beta_only_j:
    cmp %rcx, %r11
    jge .gemm_beta_only_i_next
    
    movsd (%r15, %rbx, 1), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rbx, 1)
    
    add $8, %rbx
    add $1, %rcx
    jmp .gemm_beta_only_j
    
.gemm_beta_only_i_next:
    add $1, %rax
    jmp .gemm_beta_only_i
    
.gemm_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
