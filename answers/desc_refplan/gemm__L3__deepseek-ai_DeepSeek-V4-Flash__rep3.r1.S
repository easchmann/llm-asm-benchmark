.globl gemm
.text

gemm:
    pushq %rbx
    vzeroupper
    
    # rbx = nj & -4 (vector column count)
    movq %rsi, %rbx
    andq $-4, %rbx
    
    # broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5
    
    # rows loop counter
    movq %rdi, %rdi

L_row_loop:
    # Scale C row by beta
    xorq %rax, %rax          # j = 0
    
    # Vector scale part
    cmpq %rbx, %rax
    jge L_scalar_scale
    
L_vec_scale:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl L_vec_scale
    
L_scalar_scale:
    cmpq %rsi, %rax
    jge L_k_loop_init
    
L_scl_scale:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_scl_scale
    
L_k_loop_init:
    xorq %r11, %r11          # k = 0
    movq %r9, %r10           # B row pointer = B + k*nj*8
    
L_k_loop:
    cmpq %rdx, %r11
    jge L_row_done
    
    # Load A[i][k] and scale by alpha
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # j = 0
    xorq %rax, %rax
    
    # Vector multiply part
    cmpq %rbx, %rax
    jge L_scalar_mul
    
L_vec_mul:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl L_vec_mul
    
L_scalar_mul:
    cmpq %rsi, %rax
    jge L_next_k
    
L_scl_mul:
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_scl_mul
    
L_next_k:
    # Advance B row pointer by nj*8
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    addq %rsi, %r10
    # That's 8*nj, but let's just compute it properly
    # Actually, let me use imul instead
    # r10 already points at B[k], need to add nj*8
    # But r10 was set to B + k*nj*8, so we need to add nj*8
    # Use imul since nj*8 might overflow
    movq %rsi, %r12
    shlq $3, %r12
    addq %r12, %r10
    
    incq %r11
    jmp L_k_loop
    
L_row_done:
    # Advance C row by nj*8 and A row by nk*8
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %rcx
    
    movq %rdx, %rax
    shlq $3, %rax
    addq %rax, %r8
    
    decq %rdi
    jnz L_row_loop
    
L_exit:
    vzeroupper
    popq %rbx
    ret
