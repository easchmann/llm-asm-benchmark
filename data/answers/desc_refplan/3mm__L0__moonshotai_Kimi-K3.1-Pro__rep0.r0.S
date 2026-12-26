    .text
    .globl mm3
    .type mm3, @function

    # Compute X = Y * Z, where X is p-by-q, Y is p-by-r, and Z is r-by-q.
    #
    #   rbx  = row index i
    #   rbp  = inner index k
    #   rax  = column index j
    #   r10  = q rounded down to a multiple of four
    #   r12  = base of Z
    #   r13  = current row of X
    #   r14  = current row of Y
    #   r15  = current row of Z
    .macro MM3_PRODUCT p, q, r, xbase, ybase, zbase
    movq    \xbase, %r13
    movq    \ybase, %r14
    movq    \zbase, %r12
    movq    \q, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_rows\@:
    # Initialize the current output row to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    cmpq    %r10, %rax
    jge     .Lmm3_zero_tail_test\@

.Lmm3_zero_vector\@:
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lmm3_zero_vector\@

.Lmm3_zero_tail_test\@:
    cmpq    \q, %rax
    jge     .Lmm3_zero_done\@

.Lmm3_zero_tail\@:
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    \q, %rax
    jl      .Lmm3_zero_tail\@

.Lmm3_zero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lmm3_k_loop\@:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
    cmpq    %r10, %rax
    jge     .Lmm3_column_tail_test\@

.Lmm3_column_vector\@:
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lmm3_column_vector\@

.Lmm3_column_tail_test\@:
    cmpq    \q, %rax
    jge     .Lmm3_next_k\@

.Lmm3_column_tail\@:
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    cmpq    \q, %rax
    jl      .Lmm3_column_tail\@

.Lmm3_next_k\@:
    incq    %rbp
    leaq    (%r15,\q,8), %r15
    cmpq    \r, %rbp
    jl      .Lmm3_k_loop\@

    incq    %rbx
    leaq    (%r13,\q,8), %r13
    leaq    (%r14,\r,8), %r14
    cmpq    \p, %rbx
    jl      .Lmm3_rows\@
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # E = A * B: p = ni, q = nj, r = nk.
    MM3_PRODUCT %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

    # F = C * D: p = nj, q = nl, r = nm.
    MM3_PRODUCT %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F: p = ni, q = nl, r = nj.
    MM3_PRODUCT %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
