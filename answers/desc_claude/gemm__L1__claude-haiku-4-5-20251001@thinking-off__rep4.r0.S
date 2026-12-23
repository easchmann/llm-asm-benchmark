.globl gemm
.p2align 4

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = alpha, xmm0 = alpha (as double)
    # r8 = beta, xmm1 = beta (as double)
    # r9 = C, rax = A, rdx = B
    
    # Arguments (System V calling convention):
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = alpha, xmm0 = alpha (already in xmm0)
    # r8 = beta (passed on stack or in xmm1)
    # r9 = C, [rsp+8] = A, [rsp+16] = B
    
    # Need to retrieve C, A, B from proper argument positions
    # Standard System V x86-64 calling convention for 8 arguments:
    # rdi, rsi, rdx, rcx, r8, r9, then stack
    
    # Function signature:
    # gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # Arguments:
    # rdi = ni
    # rsi = nj  
    # rdx = nk
    # rcx = alpha (integer register, but should be xmm0 for double)
    # r8 = beta (integer register, but should be xmm1 for double)
    # r9 = C
    # [rsp+8] = A
    # [rsp+16] = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Load arguments
    mov %rdi, %r10        # r10 = ni
    mov %rsi, %r11        # r11 = nj
    mov %rdx, %r12        # r12 = nk
    mov %rcx, %r13        # r13 = alpha (double in xmm0)
    mov %r8, %r14         # r14 = beta (double in xmm1)
    mov %r9, %r15         # r15 = C
    
    mov 32(%rsp), %rbx    # rbx = A (from stack)
    mov 40(%rsp), %rcx    # rcx = B (from stack)
    
    # Alpha in xmm0, beta in xmm1
    # Note: in System V ABI, floating point args come in xmm0-xmm7
    # So alpha should already be in xmm0, beta in xmm1
    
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
    jle .gemm_done
    
    # Beta scaling for this row
    mov %r15, %rdi        # C pointer
    mov %rax, %r8
    imul %r11, %r8        # r8 = i * nj
    shl $3, %r8           # r8 = i * nj * 8 (byte offset)
    add %r8, %rdi         # rdi points to C[i][0]
    
    # Scale C[i][*] by beta
    mov %r11, %r9         # r9 = nj counter
    xor %r8, %r8          # r8 = j
    
.gemm_beta_loop:
    cmp %r8, %r11
    jle .gemm_beta_done
    
    vmovsd (%rdi, %r8, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi, %r8, 8)
    
    add $1, %r8
    jmp .gemm_beta_loop
    
.gemm_beta_done:
    # Now accumulate alpha * A[i][k] * B[k][*] for all k
    xor %r8, %r8          # r8 = k
    
.gemm_loop_k:
    cmp %r8, %r12
    jle .gemm_next_i
    
    # Load A[i][k]
    mov %rax, %r9
    imul %r12, %r9        # r9 = i * nk
    add %r8, %r9          # r9 = i * nk + k
    vmovsd (%rbx, %r9, 8), %xmm2  # xmm2 = A[i][k]
    vmulsd %xmm0, %xmm2, %xmm2    # xmm2 = alpha * A[i][k]
    
    # Accumulate for all j
    xor %r9, %r9          # r9 = j
    
.gemm_loop_j:
    cmp %r9, %r11
    jle .gemm_loop_k_end
    
    # C[i][j] += alpha * A[i][k] * B[k][j]
    mov %r8, %r13d
    imul %r11, %r13d      # r13d = k * nj
    add %r9, %r13d        # r13d = k * nj + j
    
    vmovsd (%rcx, %r13, 8), %xmm3  # xmm3 = B[k][j]
    vmulsd %xmm2, %xmm3, %xmm3      # xmm3 = alpha*A[i][k]*B[k][j]
    
    mov %rax, %r13
    imul %r11, %r13       # r13 = i * nj
    add %r9, %r13         # r13 = i*nj + j
    
    vaddsd (%rdi, %r9, 8), %xmm3, %xmm3
    vmovsd %xmm3, (%rdi, %r9, 8)
    
    add $1, %r9
    jmp .gemm_loop_j
    
.gemm_loop_k_end:
    add $1, %r8
    jmp .gemm_loop_k
    
.gemm_next_i:
    add $1, %rax
    jmp .gemm_loop_i

.gemm_beta_only:
    # Just scale C by beta when nk == 0
    xor %rax, %rax        # rax = i
    
.gemm_beta_only_i:
    cmp %rax, %r10
    jle .gemm_done
    
    mov %r15, %rdi
    mov %rax, %r8
    imul %r11, %r8
    shl $3, %r8
    add %r8, %rdi
    
    xor %r8, %r8
    
.gemm_beta_only_j:
    cmp %r8, %r11
    jle .gemm_beta_only_i_next
    
    vmovsd (%rdi, %r8, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi, %r8, 8)
    
    add $1, %r8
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
