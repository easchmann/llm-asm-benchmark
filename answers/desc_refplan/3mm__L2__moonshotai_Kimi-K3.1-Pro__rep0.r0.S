    .text

    # Compute X = Y * Z.
    #
    # On entry to the macro:
    #   r13 = first row of X
    #   r14 = first row of Y
    #   r12 = base address of Z
    #   \p  = register holding the number of rows of X/Y
    #   \r  = register holding the inner dimension
    #   \q  = register holding the number of columns of X/Z
    #
    # rbx = row index, rbp = inner index, rax = column index
    # r15 = current row of Z, r10 = q rounded down to a multiple of 4.
    .macro PRODUCT p, r, q
    movq    %\q, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lrow\@:
    # Clear the current output row.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vector_test\@:
    cmpq    %r10, %rax
    jae     .Lzero_scalar_test\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector_test\@

.Lzero_scalar_test\@:
    cmpq    %\q, %rax
    jae     .Lzero_done\@
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar_test\@

.Lzero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lk_test\@:
    cmpq    %\r, %rbp
    jae     .Lrow_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lvector_test\@:
    cmpq    %r10, %rax
    jae     .Lscalar_test\@

    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lvector_test\@

.Lscalar_test\@:
    cmpq    %\q, %rax
    jae     .Lk_done\@

    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .Lscalar_test\@

.Lk_done\@:
    incq    %rbp
    leaq    (%r15,%\q,8), %r15
    jmp     .Lk_test\@

.Lrow_done\@:
    incq    %rbx
    leaq    (%r13,%\q,8), %r13
    leaq    (%r14,%\r,8), %r14
    cmpq    %\p, %rbx
    jb      .Lrow\@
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

    # Stack arguments after the six pushes:
    #   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F
    #   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # E = A * B: ni rows, inner dimension nk, nj columns.
    movq    %r9, %r13
    movq    56(%rsp), %r14
    movq    64(%rsp), %r12
    PRODUCT rdi, rdx, rsi

    # F = C * D: nj rows, inner dimension nm, nl columns.
    movq    72(%rsp), %r13
    movq    80(%rsp), %r14
    movq    88(%rsp), %r12
    PRODUCT rsi, r8, rcx

    # G = E * F: ni rows, inner dimension nj, nl columns.
    movq    96(%rsp), %r13
    movq    %r9, %r14
    movq    72(%rsp), %r12
    PRODUCT rdi, rsi, rcx

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
