.globl gemm
.text

gemm:
    pushq %rbx
    vzeroupper
    
    # rbx = nj & -4  (number of columns processed in vector part)
    movq %rsi, %rbx
    andq $-4, %rbx
    
    # broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5
    
    # row loop counter in rdi (already ni)
    
L_row_loop:
    # scale current C row by beta
    xorq %rax, %rax               # j = 0
    
    # vector scale part (j < rbx)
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
    jge L_k_init
    
L_scl_scale:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_scl_scale
    
L_k_init:
    xorq %r11, %r11               # k = 0
    movq %r9, %r10                # B row pointer = B + 0*nj*8
    
L_k_loop:
    cmpq %rdx, %r11
    jge L_row_done
    
    # load A[i][k], multiply by alpha, broadcast to ymm2
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # j = 0
    xorq %rax, %rax
    
    # vector multiply part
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
    # advance B row pointer by nj*8
    # use rax (caller-saved) as temporary
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r10
    
    incq %r11
    jmp L_k_loop
    
L_row_done:
    # advance C pointer by nj*8, A pointer by nk*8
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
