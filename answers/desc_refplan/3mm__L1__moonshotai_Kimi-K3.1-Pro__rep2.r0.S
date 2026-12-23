    .text
    .globl mm3
    .type mm3, @function

    # Compute one matrix product.
    #
    # On entry to the macro:
    #   r13 = first row of the output matrix X
    #   r14 = first row of the left input matrix Y
    #   r12 = base of the right input matrix Z
    #   \p  = number of rows of X and Y
    #   \q  = number of columns of X and Z
    #   \r  = number of columns of Y and rows of Z
    #
    # X is p by q, Y is p by r, and Z is r by q.
    .macro PRODUCT p, q, r
    movq    \q, %r10
    andq    $-4, %r10              # number of columns handled by vectors
    movq    \q, %r11
    shlq    $3, %r11               # output/Z row stride in bytes
    xorl    %ebx, %ebx             # i = 0

.Lmm3_row\@:
    # Zero the complete output row before accumulating into it.
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax             # j = 0

.Lmm3_zero_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm3_zero_scalar\@
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector\@

.Lmm3_zero_scalar\@:
    cmpq    \q, %rax
    jge     .Lmm3_zero_done\@
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar\@

.Lmm3_zero_done\@:
    xorl    %ebp, %ebp             # k = 0
    movq    %r12, %r15             # Z row 0

.Lmm3_k\@:
    cmpq    \r, %rbp
    jge     .Lmm3_row_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax             # j = 0

.Lmm3_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm3_scalar\@
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_vector\@

.Lmm3_scalar\@:
    cmpq    \q, %rax
    jge     .Lmm3_next_k\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_scalar\@

.Lmm3_next_k\@:
    incq    %rbp
    addq    %r11, %r15             # next row of Z
    jmp     .Lmm3_k\@

.Lmm3_row_done\@:
    addq    %r11, %r13             # next row of X
    movq    \r, %rax
    shlq    $3, %rax
    addq    %rax, %r14             # next row of Y
    incq    %rbx
    cmpq    \p, %rbx
    jl      .Lmm3_row\@
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # E = A * B
    # p = ni, q = nj, r = nk
    movq    %r9, %r13              # E
    movq    56(%rsp), %r14         # A
    movq    64(%rsp), %r12         # B
    PRODUCT %rdi, %rsi, %rdx

    # F = C * D
    # p = nj, q = nl, r = nm
    movq    72(%rsp), %r13         # F
    movq    80(%rsp), %r14         # C
    movq    88(%rsp), %r12         # D
    PRODUCT %rsi, %rcx, %r8

    # G = E * F
    # p = ni, q = nl, r = nj
    movq    96(%rsp), %r13         # G
    movq    %r9, %r14              # E
    movq    72(%rsp), %r12         # F
    PRODUCT %rdi, %rcx, %rsi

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
