    .text
    .globl blend_product
    .type blend_product, @function

blend_product:
    # Arguments:
    #   rdi = P, rsi = U, rdx = V
    #   xmm0 = s, xmm1 = t
    #   rcx = rows, r8 = cols, r9 = inner

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %rbx              # Preserve the original P pointer

    # Replicate t and s into all four lanes of YMM registers.
    vmovddup    %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vmovddup    %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    # First scale every element of P by t.  P is contiguous in memory.
    movq    %rcx, %rax
    imulq   %r8, %rax               # Total number of elements: rows * cols
    movq    %rax, %r10

    cmpq    $4, %r10
    jb      .Lscale_tail

.Lscale_vector:
    vmovupd (%rdi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %rdi
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lscale_vector

.Lscale_tail:
    testq   %r10, %r10
    jz      .Lscale_done

.Lscale_scalar:
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rdi
    decq    %r10
    jne     .Lscale_scalar

.Lscale_done:
    movq    %rbx, %rdi              # P column pointer

    movq    %rcx, %r12
    andq    $-4, %r12               # Number of rows handled by vector loops
    leaq    (,%rcx,8), %r13         # Size of one column in bytes

    # For each output column j:
    #   for k = 0 .. inner-1:
    #     factor = s * V[k,j]
    #     P[:,j] += factor * U[:,k]
.Lcolumn_loop:
    movq    %r9, %rax               # Remaining k iterations
    movq    %rsi, %r11              # Pointer to U column k

.Linner_loop:
    vbroadcastsd (%rdx), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5     # All lanes contain s * V[k,j]

    xorl    %r10d, %r10d            # Row index i

.Lproduct_vector_test:
    cmpq    %r12, %r10
    jae     .Lproduct_tail_test

    vmovupd (%r11,%r10,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vmovupd (%rdi,%r10,8), %ymm6
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd %ymm6, (%rdi,%r10,8)

    addq    $4, %r10
    jmp     .Lproduct_vector_test

.Lproduct_tail_test:
    cmpq    %rcx, %r10
    jae     .Lnext_inner

.Lproduct_scalar:
    vmovsd  (%r11,%r10,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  (%rdi,%r10,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%r10,8)

    incq    %r10
    cmpq    %rcx, %r10
    jb      .Lproduct_scalar

.Lnext_inner:
    addq    $8, %rdx                # Next element in the current V column
    addq    %r13, %r11              # Next U column
    decq    %rax
    jne     .Linner_loop

    addq    %r13, %rdi              # Next P column
    decq    %r8
    jne     .Lcolumn_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size blend_product, .-blend_product
    .section .note.GNU-stack,"",@progbits
