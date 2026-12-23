.globl gemm
.type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk

    movq %rsi, %rbx          # nj
    andq $-4, %rbx           # vector end

    vbroadcastsd %xmm1, %ymm5

    imulq $8, %r13, %rdi     # stride_C = nj*8
    imulq $8, %r14, %r8      # stride_A = nk*8
    imulq $8, %r13, %r9      # stride_B = nj*8 (reuse r9? B pointer is in r9, but we can reassign)

    movq %rcx, %rdx          # C pointer
    movq %r8,  %rax          # A pointer (original)
    movq %r9,  %r8           # B pointer (original)

.row_loop:
    testq %r12, %r12
    jz .done

    # scale C row by beta
    xorq %rcx, %rcx
    cmpq %rbx, %rcx
    jge .scale_scalar
.scale_vec:
    vmovupd (%rdx,%rcx,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq $4, %rcx
    cmpq %rbx, %rcx
    jl .scale_vec
.scale_scalar:
    cmpq %r13, %rcx
    jge .k_loop
    vmovsd (%rdx,%rcx,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .scale_scalar

.k_loop:
    xorq %r11, %r11          # k = 0
    movq %r8, %r10           # r10 = B row pointer (start of B)

.k_iter:
    cmpq %r14, %r11
    jge .next_row

    # s = alpha * A[i][k]
    vmovsd (%rax,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq %rcx, %rcx
    cmpq %rbx, %rcx
    jge .k_scalar

.k_vec:
    vmovupd (%rdx,%rcx,8), %ymm3
    vmovupd (%r10,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rcx,8)
    addq $4, %rcx
    cmpq %rbx, %rcx
    jl .k_vec

.k_scalar:
    cmpq %r13, %rcx
    jge .next_k
    vmovsd (%rdx,%rcx,8), %xmm3
    vmovsd (%r10,%rcx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .k_scalar

.next_k:
    incq %r11
    addq %rdi, %r10          # next row of B (nj*8)
    jmp .k_iter

.next_row:
    addq %rdi, %rdx          # C += nj*8
    addq %r8, %rax           # A += nk*8
    decq %r12
    jmp .row_loop

.done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
