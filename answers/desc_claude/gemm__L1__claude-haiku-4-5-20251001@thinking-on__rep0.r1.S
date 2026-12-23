.globl gemm
.text
.align 16

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %r10, %r10        # i = 0
    
.loop_i:
    cmpq %rdi, %r10        # while i < ni
    jge .exit_i
    
    movq %r10, %r11
    imulq %rsi, %r11       # r11 = i * nj
    
    # Scale C[i, :] by beta
    xorq %r12, %r12        # j = 0
    
    cmpq $4, %rsi
    jl .scale_scalar
    
    movq %rsi, %r14
    subq $3, %r14          # r14 = nj - 3
    
.scale_avx2:
    cmpq %r14, %r12
    jge .scale_scalar
    
    movq %r11, %rax
    addq %r12, %rax
    vmovupd (%rcx, %rax, 8), %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx, %rax, 8)
    
    addq $4, %r12
    jmp .scale_avx2
    
.scale_scalar:
    cmpq %rsi, %r12
    jge .scale_done
    
    movq %r11, %rax
    addq %r12, %rax
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %rax, 8)
    
    incq %r12
    jmp .scale_scalar
    
.scale_done:
    
    # k loop: add alpha * A[i, k] * B[k, j] for all k, j
    xorq %r13, %r13        # k = 0
    
.loop_k:
    cmpq %rdx, %r13        # while k < nk
    jge .exit_k
    
    # Load A[i, k] and multiply by alpha
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r13, %rax
    movsd (%r8, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2    # xmm2 = alpha * A[i, k]
    
    xorq %r12, %r12        # j = 0
    
    cmpq $4, %rsi
    jl .accum_scalar
    
    movq %rsi, %r14
    subq $3, %r14
    
.accum_avx2:
    cmpq %r14, %r12
    jge .accum_scalar
    
    # Load B[k, j..j+3]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    vmovupd (%r9, %rax, 8), %ymm3
    
    # Broadcast alpha*A[i,k] and multiply
    vbroadcastsd %xmm2, %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    
    # Load C[i, j..j+3], add, and store
    movq %r11, %rax
    addq %r12, %rax
    vmovupd (%rcx, %rax, 8), %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rax, 8)
    
    addq $4, %r12
    jmp .accum_avx2
    
.accum_scalar:
    cmpq %rsi, %r12
    jge .exit_j
    
    # Load B[k, j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Compute alpha * A[i, k] * B[k, j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    # Add to C[i, j]
    movq %r11, %rax
    addq %r12, %rax
    addsd (%rcx, %rax, 8), %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    incq %r12
    jmp .accum_scalar
    
.exit_j:
    
    incq %r13
    jmp .loop_k
    
.exit_k:
    
    incq %r10
    jmp .loop_i
    
.exit_i:
    
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
