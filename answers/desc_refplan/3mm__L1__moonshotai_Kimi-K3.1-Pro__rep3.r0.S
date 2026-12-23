    .text

    # Compute X = Y * Z.
    # p, r, q are registers holding the row count, inner dimension,
    # and column count. x, y, z are pointer registers or stack operands.
    .macro MM3_PRODUCT p, rr, q, x, y, z, tag
    movq    \z, %r12                # Start of Z
    movq    \x, %r13                # Current row of X
    movq    \y, %r14                # Current row of Y
    movq    \q, %r10
    andq    $-4, %r10               # Number of columns in vector part
    leaq    0(,\q,8), %r11          # Z/X row stride in bytes
    xorl    %ebx, %ebx              # i = 0

.Lmm3_i_loop_\tag:
    # Zero the current output row.
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax              # j = 0

.Lmm3_zero_vector_\tag:
    cmpq    %r10, %rax
    jae     .Lmm3_zero_scalar_\tag
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector_\tag

.Lmm3_zero_scalar_\tag:
    cmpq    \q, %rax
    jae     .Lmm3_zero_done_\tag
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar_\tag

.Lmm3_zero_done_\tag:
    xorl    %ebp, %ebp              # k = 0
    movq    %r12, %r15              # Current row of Z

.Lmm3_k_loop_\tag:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax              # j = 0

.Lmm3_vector_loop_\tag:
    cmpq    %r10, %rax
    jae     .Lmm3_scalar_loop_\tag
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_vector_loop_\tag

.Lmm3_scalar_loop_\tag:
    cmpq    \q, %rax
    jae     .Lmm3_k_done_\tag
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_scalar_loop_\tag

.Lmm3_k_done_\tag:
    addq    %r11, %r15              # Next row of Z
    incq    %rbp
    cmpq    \rr, %rbp
    jb      .Lmm3_k_loop_\tag

    incq    %rbx                    # Next output row
    addq    %r11, %r13
    leaq    0(,\rr,8), %rax
    addq    %rax, %r14              # Next row of Y
    cmpq    \p, %rbx
    jb      .Lmm3_i_loop_\tag
    .endm

    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MM3_PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp), 1

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MM3_PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp), 2

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MM3_PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp), 3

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
