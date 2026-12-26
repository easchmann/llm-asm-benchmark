.globl gemm

gemm:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    movq %r9, %r10        # Copy B to r10
    
    # Check dimensions
    testq %rdi, %rdi
    jle .done
    testq %rsi, %rsi
    jle .done
    testq %rdx, %rdx
    jle .done
    
    xorq %r11, %r11       # i = 0
    
.loop_i:
    cmpq %rdi, %r11
    jge .done
    
    movq %r11, %rax
    imulq %rdx, %rax      # i * nk
    movq %rax, %r14
    
    movq %r11, %rax
    imulq %rsi, %rax      # i * nj
    movq %rax, %r15
    
    xorq %r12, %r12       # j = 0
    
.loop_j_check:
    movq %r12, %rax
    addq $4, %rax
    cmpq %rsi, %rax
    jg .loop_j_scalar
    
    # Vectorized loop for 4 columns
    vpxor %ymm2, %ymm2, %ymm2
    xorq %r13, %r13
    
.loop_k_vec:
    cmpq %rdx, %r13
    jge .update_c_vec
    
    movq %r14, %rax
    addq %r13, %rax
    movsd (%r8, %rax, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    vmovupd (%r10, %rax, 8), %ymm4
    
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    
    incq %r13
    jmp .loop_k_vec
    
.update_c_vec:
    vbroadcastsd %xmm0, %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    
    movq %r15, %rax
    addq %r12, %rax
    vmovupd (%rcx, %rax, 8), %ymm3
    
    vbroadcastsd %xmm1, %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx, %rax, 8)
    
    addq $4, %r12
    jmp .loop_j_check
    
.loop_j_scalar:
    cmpq %rsi, %r12
    jge .next_i
    
    xorpd %xmm2, %xmm2
    xorq %r13, %r13
    
.loop_k_scalar:
    cmpq %rdx, %r13
    jge .update_c_scalar
    
    movq %r14, %rax
    addq %r13, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r13
    jmp .loop_k_scalar
    
.update_c_scalar:
    mulsd %xmm0, %xmm2
    
    movq %r15, %rax
    addq %r12, %rax
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%rcx, %rax, 8)
    
    incq %r12
    jmp .loop_j_scalar
    
.next_i:
    incq %r11
    jmp .loop_i
    
.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
