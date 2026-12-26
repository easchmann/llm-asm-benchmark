.globl gemm
.type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi=ni, rsi=nj, rdx=nk
    # rcx=C, r8=A, r9=B
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk

    movq %rcx, %rbx          # C
    movq %r8, %r15           # A
    movq %r9, %r10           # B

    # strides
    imulq $8, %r13, %rdi     # stride_C = nj*8
    imulq $8, %r14, %rsi     # stride_A = nk*8
    imulq $8, %r13, %rdx     # stride_B = nj*8

    # vector end
    movq %r13, %r11
    andq $-4, %r11

    vbroadcastsd %xmm1, %ymm5

    # current row pointers
    movq %rbx, %rcx          # C_row
    movq %r15, %r8           # A_row

.row_loop:
    testq %r12, %r12
    jz .done

    # scale C row
    xorq %rax, %rax
    cmpq %r11, %rax
    jge .scale_scalar
.scale_vec:
    vmovupd (%rcx,%rax,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %r11, %rax
    jl .scale_vec
.scale_scalar:
    cmpq %r13, %rax
    jge .k_loop
    vmovsd (%rcx,%rax,8), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6
    vmovsd %xmm6, (%rcx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .scale_scalar

.k_loop:
    xorq %r9, %r9            # k=0
    movq %r10, %rsi          # B_row = B

.k_iter:
    cmpq %r14, %r9
    jge .next_row

    vmovsd (%r8,%r9,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq %rax, %rax
    cmpq %r11, %rax
    jge .k_scalar
.k_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %r11, %rax
    jl .k_vec
.k_scalar:
    cmpq %r13, %rax
    jge .next_k
    vmovsd (%rcx,%rax,8), %xmm3
    vmovsd (%rsi,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .k_scalar

.next_k:
    incq %r9
    addq %rdx, %rsi          # B_row += stride_B
    jmp .k_iter

.next_row:
    addq %rdi, %rcx          # C_row += stride_C
    movq %r14, %rax
    imulq $8, %rax, %rax     # stride_A
    addq %rax, %r8           # A_row += stride_A
    decq %r12
    jmp .row_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
