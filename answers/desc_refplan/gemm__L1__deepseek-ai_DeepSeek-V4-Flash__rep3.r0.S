    .text
    .globl gemm
gemm:
    pushq %rbx
    vzeroupper

    # rbx = nj & ~3  (end of vector columns)
    movq %rsi, %rbx
    andq $-4, %rbx

    # ymm5 = beta broadcast
    vbroadcastsd %xmm1, %ymm5

    # rdi = row index i (default count = ni)
    # rcx = C row pointer, r8 = A row pointer

.row_loop:
    # Check if i == ni
    testq %rdi, %rdi
    jz .done

    # ---- Scale C row by beta ----
    # vector part j < rbx step 4
    xorl %eax, %eax
    cmpq %rbx, %rax
    jge .scale_scalar

.scale_vector:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .scale_vector

.scale_scalar:
    # scalar part for j = rbx .. nj-1
    cmpq %rsi, %rax
    jge .scale_done
.scale_scalar_loop:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .scale_scalar_loop
.scale_done:

    # ---- k loop ----
    xorl %r11d, %r11d          # k = 0
    movq %r9, %r10             # r10 = B row pointer (B + k*8*nj)
    
.k_loop:
    cmpq %rdx, %r11
    jge .row_end

    # s = alpha * A[i][k]
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2   # broadcast s to ymm2

    # vector part j < rbx step 4
    xorl %eax, %eax
    cmpq %rbx, %rax
    jge .k_scalar

.k_vector:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .k_vector

.k_scalar:
    # scalar part for j = rbx .. nj-1
    cmpq %rsi, %rax
    jge .k_done
.k_scalar_loop:
    movsd (%r10,%rax,8), %xmm3
    mulsd %xmm2, %xmm3         # s*B[k][j]
    movsd (%rcx,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .k_scalar_loop
    
.k_done:
    # advance r10 by 8*nj (next row of B)
    imulq $8, %rsi, %r12
    addq %r12, %r10
    incq %r11
    jmp .k_loop

.row_end:
    # advance C row by 8*nj, A row by 8*nk
    imulq $8, %rsi, %r12
    addq %r12, %rcx
    imulq $8, %rdx, %r12
    addq %r12, %r8
    decq %rdi
    jmp .row_loop

.done:
    vzeroupper
    popq %rbx
    ret
