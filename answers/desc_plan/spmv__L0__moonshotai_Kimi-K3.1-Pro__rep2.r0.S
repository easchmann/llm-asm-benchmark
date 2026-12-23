    .text
    .p2align 4
    .globl spmv
    .type spmv, @function
spmv:
    # ncols is not needed; replace it with the output pointer.
    movq    8(%rsp), %rsi

.Lspmv_row:
    # rax = rowptr[i], r10 = rowptr[i+1], xmm0 = +0.0.
    movq    (%rdx), %rax
    movq    8(%rdx), %r10
    vxorpd  %xmm0, %xmm0, %xmm0

.Lspmv_vector_test:
    # Process four nonzeros when at least four remain in this row.
    movq    %r10, %r11
    subq    %rax, %r11
    cmpq    $4, %r11
    jl      .Lspmv_scalar_test

    vmovupd (%r8,%rax,8), %ymm1
    vmovdqu (%rcx,%rax,8), %ymm2

    # Gather x[col[k..k+3]] using full 64-bit indices.
    vpcmpeqd %ymm4, %ymm4, %ymm4
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3

    # ymm1 now holds val[k..k+3] * x[col[k..k+3]].
    vmulpd  %ymm3, %ymm1, %ymm1

    # Add the products to the scalar sum in their original order.
    vaddsd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vpermilpd $1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    addq    $4, %rax
    jmp     .Lspmv_vector_test

.Lspmv_scalar_test:
    cmpq    %r10, %rax
    jge     .Lspmv_store

    movq    (%rcx,%rax,8), %r11
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lspmv_scalar_test

.Lspmv_store:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jne     .Lspmv_row

    vzeroupper
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
