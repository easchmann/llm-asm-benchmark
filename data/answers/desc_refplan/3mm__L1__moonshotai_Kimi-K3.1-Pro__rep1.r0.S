    .text

    /*
     * Compute X = Y * Z for one product.
     *
     * On entry to the macro:
     *   r13 = X, r14 = Y, r12 = Z
     *   \p = number of rows of X/Y
     *   \r = shared dimension
     *   \q = number of columns of X/Z
     *
     * rbx = row index, rbp = inner index, rax = column index
     * r15 = current row of Z, r10 = \q rounded down to a multiple of 4
     */
    .macro MM3_PRODUCT p, r, q
    movq    \q, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_row\@:
    /* Clear the output row before accumulating into it. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lmm3_zero_vector\@:
    cmpq    %r10, %rax
    jae     .Lmm3_zero_scalar\@
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector\@

.Lmm3_zero_scalar\@:
    cmpq    \q, %rax
    jae     .Lmm3_zero_done\@
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar\@

.Lmm3_zero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lmm3_k_loop\@:
    cmpq    \r, %rbp
    jae     .Lmm3_row_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm3_vector_loop\@:
    cmpq    %r10, %rax
    jae     .Lmm3_scalar_loop\@

    vmovups (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovups (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lmm3_vector_loop\@

.Lmm3_scalar_loop\@:
    cmpq    \q, %rax
    jae     .Lmm3_next_k\@

    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .Lmm3_scalar_loop\@

.Lmm3_next_k\@:
    incq    %rbp
    leaq    (%r15,\q,8), %r15
    jmp     .Lmm3_k_loop\@

.Lmm3_row_done\@:
    incq    %rbx
    leaq    (%r13,\q,8), %r13
    leaq    (%r14,\r,8), %r14
    cmpq    \p, %rbx
    jb      .Lmm3_row\@
    .endm

    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B: p = ni, r = nk, q = nj. */
    movq    %r9, %r13
    movq    56(%rsp), %r14
    movq    64(%rsp), %r12
    MM3_PRODUCT %rdi, %rdx, %rsi

    /* F = C * D: p = nj, r = nm, q = nl. */
    movq    72(%rsp), %r13
    movq    80(%rsp), %r14
    movq    88(%rsp), %r12
    MM3_PRODUCT %rsi, %r8, %rcx

    /* G = E * F: p = ni, r = nj, q = nl. */
    movq    96(%rsp), %r13
    movq    %r9, %r14
    movq    72(%rsp), %r12
    MM3_PRODUCT %rdi, %rsi, %rcx

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    vzeroupper
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
