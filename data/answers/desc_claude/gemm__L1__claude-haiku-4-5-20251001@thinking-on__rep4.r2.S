.text
.globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    # Check for empty matrix
    test %rdi, %rdi
    jz .Lexit
    test %rsi, %rsi
    jz .Lexit
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Move pointers to callee-saved registers for consistency
    # rcx = C (already in correct register)
    mov %r8, %r14        # r14 = A (callee-saved)
    # r9 = B (in caller-saved but ok)
    
    # Main i loop
    xor %r12, %r12       # i = 0
    
.Li_loop:
    cmp %r12, %rdi
    jge .Ldone
    
    # Phase 1: Scale C[i][*] by beta
    xor %rbx, %rbx       # j = 0
    
.Lbeta_loop:
    cmp %rbx, %rsi
    jge .Lbeta_done
    
    # Offset = (i*nj + j) * 8
    mov %r12, %r13
    imul %rsi, %r13      # r13 = i * nj
    add %rbx, %r13       # r13 = i * nj + j
    shl $3, %r13         # r13 *= 8
    
    movsd (%rcx, %r13), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r13)
    
    inc %rbx
    jmp .Lbeta_loop
    
.Lbeta_done:
    # Phase 2: K loop
    xor %r10, %r10       # k = 0
    
.Lk_loop:
    cmp %r10, %rdx
    jge .Lk_done
    
    # Load A[i][k]
    mov %r12, %r13
    imul %rdx, %r13      # r13 = i * nk
    add %r10, %r13       # r13 = i * nk + k
    shl $3, %r13         # r13 *= 8
    
    movsd (%r14, %r13), %xmm2
    mulsd %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    
    # Inner J loop
    xor %rbx, %rbx       # j = 0
    
.Lj_loop:
    cmp %rbx, %rsi
    jge .Lj_done
    
    # Compute C[i][j] offset: (i*nj + j) * 8
    mov %r12, %r13
    imul %rsi, %r13
    add %rbx, %r13
    shl $3, %r13
    
    # Compute B[k][j] offset: (k*nj + j) * 8
    mov %r10, %rax
    imul %rsi, %rax
    add %rbx, %rax
    shl $3, %rax
    
    # Load B[k][j], multiply by alpha*A[i][k], add to C[i][j]
    movsd (%r9, %rax), %xmm3
    mulsd %xmm2, %xmm3   # xmm3 = alpha * A[i][k] * B[k][j]
    movsd (%rcx, %r13), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx, %r13)
    
    inc %rbx
    jmp .Lj_loop
    
.Lj_done:
    inc %r10
    jmp .Lk_loop
    
.Lk_done:
    inc %r12
    jmp .Li_loop
    
.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Lexit:
    ret
