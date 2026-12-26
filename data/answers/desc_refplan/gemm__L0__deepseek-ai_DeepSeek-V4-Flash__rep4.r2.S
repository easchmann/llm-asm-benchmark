.globl gemm
.type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original pointers and sizes
    movq %rcx, %r13          # C pointer
    movq %r8,  %r12          # A pointer
    movq %r9,  %r14          # B pointer
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %rbx          # nk

    # Vector end = nj & ~3
    movq %rsi, %r8
    andq $-4, %r8

    vbroadcastsd %xmm1, %ymm5   # beta in all lanes

    # Strides
    imulq $8, %rsi, %rcx     # stride_C = nj*8
    imulq $8, %rdx, %r9      # stride_A = nk*8
    imulq $8, %rsi, %rdi     # stride_B = nj*8

    # Current pointers
    movq %r13, %rdx          # C_row
    movq %r12, %rax          # A_row

.row_loop:
    testq %r10, %r10
    jz .done

    # Scale C row by beta
    xorq %r15, %r15          # j = 0
    cmpq %r8, %r15
    jge .scale_scalar
.scale_vec:
    vmovupd (%rdx,%r15,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r15,8)
    addq $4, %r15
    cmpq %r8, %r15
    jl .scale_vec
.scale_scalar:
    cmpq %r11, %r15
    jge .k_loop
    vmovsd (%rdx,%r15,8), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6
    vmovsd %xmm6, (%rdx,%r15,8)
    incq %r15
    cmpq %r11, %r15
    jl .scale_scalar

.k_loop:
    xorq %r12, %r12          # k = 0
    movq %r14, %rsi          # B_row = B

.k_iter:
    cmpq %rbx, %r12
    jge .next_row

    # s = alpha * A[i][k]
    vmovsd (%rax,%r12,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq %r15, %r15          # j = 0
    cmpq %r8, %r15
    jge .k_scalar

.k_vec:
    vmovupd (%rdx,%r15,8), %ymm3
    vmovupd (%rsi,%r15,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r15,8)
    addq $4, %r15
    cmpq %r8, %r15
    jl .k_vec

.k_scalar:
    cmpq %r11, %r15
    jge .next_k
    vmovsd (%rdx,%r15,8), %xmm3
    vmovsd (%rsi,%r15,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx,%r15,8)
    incq %r15
    cmpq %r11, %r15
    jl .k_scalar

.next_k:
    incq %r12
    addq %rdi, %rsi          # B_row += stride_B
    jmp .k_iter

.next_row:
    addq %rcx, %rdx          # C += stride_C
    addq %r9, %rax           # A += stride_A
    decq %r10
    jmp .row_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
