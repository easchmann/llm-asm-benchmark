.globl gemm
gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    # Broadcast beta to all 4 double elements in ymm1
    vbroadcastsd %xmm1, %ymm1
    
    xorq %r10, %r10
.Lgemm_i_loop:
    cmpq %rdi, %r10
    jge .Lgemm_done
    
    xorq %r11, %r11
.Lgemm_j_loop:
    cmpq %rsi, %r11
    jge .Lgemm_j_done
    
    movq %rsi, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .Lgemm_j_scalar
    
    # VECTOR version: process 4 elements at a time
    
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    shlq $3, %rax
    addq %rcx, %rax
    movq %rax, %r12
    
    vmovupd (%rax), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    
    xorq %r13, %r13
.Lgemm_k_loop_vec:
    cmpq %rdx, %r13
    jge .Lgemm_k_done_vec
    
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r13, %rax
    movsd (%r8,%rax,8), %xmm3
    mulsd %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r9,%rax,8), %ymm4
    
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    
    incq %r13
    jmp .Lgemm_k_loop_vec
    
.Lgemm_k_done_vec:
    vmovupd %ymm2, (%r12)
    addq $4, %r11
    jmp .Lgemm_j_loop
    
.Lgemm_j_scalar:
    # Scalar version: process remaining elements
    
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    
    xorq %r13, %r13
.Lgemm_k_loop_scalar:
    cmpq %rdx, %r13
    jge .Lgemm_k_done_scalar
    
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r13, %rax
    movsd (%r8,%rax,8), %xmm3
    
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%r9,%rax,8), %xmm4
    
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r13
    jmp .Lgemm_k_loop_scalar
    
.Lgemm_k_done_scalar:
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm2, (%rcx,%rax,8)
    
    incq %r11
    jmp .Lgemm_j_loop
    
.Lgemm_j_done:
    incq %r10
    jmp .Lgemm_i_loop
    
.Lgemm_done:
    popq %r13
    popq %r12
    popq %rbp
    ret
