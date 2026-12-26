    .text
    .globl  mm3
    .type   mm3, @function

    # Compute X = Y * Z.
    #
    # PREG: number of rows of X and Y
    # RREG: shared inner dimension
    # QREG: number of columns of X and Z
    # XSRC, YSRC, ZSRC: base-address operands
    #
    # Register allocation within the expansion:
    #   rbx  = row index i
    #   rbp  = inner index k
    #   rax  = column index j
    #   r10  = QREG & -4
    #   r12  = base of Z
    #   r13  = current row of X
    #   r14  = current row of Y
    #   r15  = current row of Z
    .macro MM3_PRODUCT PREG, RREG, QREG, XSRC, YSRC, ZSRC
    movq    \XSRC, %r13
    movq    \YSRC, %r14
    movq    \ZSRC, %r12
    movq    \QREG, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_row\@:
    # Clear the current output row.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lmm3_zero_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm3_zero_scalar\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector\@

.Lmm3_zero_scalar\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_k_setup\@
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar\@

.Lmm3_k_setup\@:
    movq    %r12, %r15
    xorl    %ebp, %ebp

.Lmm3_k_loop\@:
    cmpq    \RREG, %rbp
    jge     .Lmm3_row_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm3_j_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm3_j_scalar\@

    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lmm3_j_vector\@

.Lmm3_j_scalar\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_k_advance\@

    vmulsd  (%r15,%rax,8), %xmm0, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .Lmm3_j_scalar\@

.Lmm3_k_advance\@:
    incq    %rbp
    leaq    (%r15,\QREG,8), %r15
    jmp     .Lmm3_k_loop\@

.Lmm3_row_done\@:
    incq    %rbx
    leaq    (%r13,\QREG,8), %r13
    leaq    (%r14,\RREG,8), %r14
    cmpq    \PREG, %rbx
    jl      .Lmm3_row\@
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After the six pushes, stack arguments are:
    #   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp)
    #   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

    # E = A * B: p = ni, r = nk, q = nj.
    MM3_PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    # F = C * D: p = nj, r = nm, q = nl.
    MM3_PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F: p = ni, r = nj, q = nl.
    MM3_PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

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
