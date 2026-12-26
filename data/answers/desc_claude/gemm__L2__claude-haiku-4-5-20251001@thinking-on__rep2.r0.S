.text
.globl gemm

gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # Arguments:
    # rdi: ni, rsi: nj, rdx: nk
    # xmm0: alpha, xmm1: beta
    # r8: *C, r9: *A
    # [rsp+8]: *B (after return address at [rsp])
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load B pointer from stack
    mov 16(%rbp), %rbx
    
    # Store dimensions in callee-saved registers
    mov %rdi, %r12  # ni
    mov %rsi, %r13  # nj
    mov %rdx, %r14  # nk
    
    # Loop over rows i
    xor %r15, %r15
    
.loop_i:
    cmp %r12, %r15
    jge .end_i
    
    # Loop over columns j
    xor %r10, %r10
    
.loop_j:
    # Check if we can process 4 columns at once
    mov %r10, %rax
    add $4, %rax
    cmp %r13, %rax
    jle .vector_path
    
    # Scalar path for remaining columns
    cmp %r13, %r10
    jge .end_j
    
.scalar_path:
    # Compute C[i,j] = alpha * sum(A[i,k]*B[k,j]) + beta * C[i,j]
    
    # Calculate offset for C[i,j]: (i*nj + j)*8
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    
    # Load C[i,j] and scale by beta
    movsd (%r8, %rax), %xmm2
    mulsd %xmm1, %xmm2
    
    # Initialize dot product accumulator
    xorpd %xmm3, %xmm3
    
    xor %r11, %r11
    
.scalar_k_loop:
    cmp %r14, %r11
    jge .scalar_k_end
    
    # Load A[i,k]
    mov %r15, %rax
    imul %r14, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm4
    
    # Load B[k,j]
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rbx, %rax), %xmm5
    
    # Accumulate A[i,k] * B[k,j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r11
    jmp .scalar_k_loop
    
.scalar_k_end:
    # Compute alpha * sum + beta * C[i,j]
    mulsd %xmm0, %xmm3
    addsd %xmm2, %xmm3
    
    # Store result
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    movsd %xmm3, (%r8, %rax)
    
    inc %r10
    jmp .loop_j
    
.vector_path:
    # Process 4 columns at once using AVX2
    
    # Load C[i, j:j+4]
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    vmovupd (%r8, %rax), %ymm2
    
    # Scale C by beta
    vbroadcastsd %xmm1, %ymm7
    vmulpd %ymm7, %ymm2, %ymm2
    
    # Initialize accumulator
    vxorpd %ymm3, %ymm3, %ymm3
    
    xor %r11, %r11
    
.vector_k_loop:
    cmp %r14, %r11
    jge .vector_k_end
    
    # Load A[i,k]
    mov %r15, %rax
    imul %r14, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm4
    
    # Broadcast A[i,k] to all 4 positions
    vbroadcastsd %xmm4, %ymm4
    
    # Load B[k, j:j+4]
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    vmovupd (%rbx, %rax), %ymm5
    
    # Accumulate A[i,k] * B[k,j:j+4]
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm3, %ymm6, %ymm3
    
    inc %r11
    jmp .vector_k_loop
    
.vector_k_end:
    # Compute alpha * sum
    vbroadcastsd %xmm0, %ymm7
    vmulpd %ymm7, %ymm3, %ymm3
    
    # Add beta * C
    vaddpd %ymm2, %ymm3, %ymm3
    
    # Store result C[i, j:j+4]
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    vmovupd %ymm3, (%r8, %rax)
    
    add $4, %r10
    jmp .loop_j
    
.end_j:
    inc %r15
    jmp .loop_i
    
.end_i:
    vzeroupper
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
