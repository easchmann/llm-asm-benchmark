    .text
    .p2align 4
    .globl combo_matvec
    .type combo_matvec, @function

combo_matvec:
    # System V arguments:
    #   rdi = out, rsi = Q, xmm0 = b2, rdx = n
    #   rcx = work (unused), r8 = P, xmm1 = a1, r9 = xv

    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdx, %r12              # r12 = n
    movq    %rdx, %r13
    shlq    $3, %r13                # r13 = matrix column stride in bytes

    # Replicate the two scalar multipliers in all four vector lanes.
    vbroadcastsd %xmm1, %ymm15      # a1
    vbroadcastsd %xmm0, %ymm14      # b2

    # out is used as the accumulator, so initialize it to zero.
    vxorpd  %ymm10, %ymm10, %ymm10
    movq    %r12, %r10
    andq    $-4, %r10               # number of elements handled by vectors
    xorl    %eax, %eax

.Lzero_vector_loop:
    cmpq    %r10, %rax
    jge     .Lzero_scalar_loop
    vmovupd %ymm10, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector_loop

.Lzero_scalar_loop:
    cmpq    %r12, %rax
    jge     .Lstart_columns
    vmovsd  %xmm10, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar_loop

.Lstart_columns:
    movq    %r12, %r14              # number of columns remaining

    # For each column j, accumulate
    #   out += (a1*xv[j]) * P[:,j] + (b2*xv[j]) * Q[:,j].
    # r8 and rsi advance to successive matrix columns.
.Lcolumn_loop:
    vbroadcastsd (%r9), %ymm13      # xv[j]
    vmulpd  %ymm15, %ymm13, %ymm12  # a1 * xv[j]
    vmulpd  %ymm14, %ymm13, %ymm11  # b2 * xv[j]

    movq    %r12, %r10
    andq    $-4, %r10
    xorl    %eax, %eax

.Lrow_vector_loop:
    cmpq    %r10, %rax
    jge     .Lrow_scalar_loop

    vmovupd (%r8,%rax,8), %ymm5
    vmulpd  %ymm12, %ymm5, %ymm5

    vmovupd (%rsi,%rax,8), %ymm6
    vmulpd  %ymm11, %ymm6, %ymm6

    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd (%rdi,%rax,8), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector_loop

.Lrow_scalar_loop:
    cmpq    %r12, %rax
    jge     .Lnext_column

    # The low lanes of xmm12 and xmm11 hold the scalar coefficients.
    vmovsd  (%r8,%rax,8), %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5

    vmovsd  (%rsi,%rax,8), %xmm6, %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6

    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  (%rdi,%rax,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar_loop

.Lnext_column:
    addq    %r13, %r8               # next P column
    addq    %r13, %rsi              # next Q column
    addq    $8, %r9                 # next xv element
    decq    %r14
    jne     .Lcolumn_loop

    vzeroupper

    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size combo_matvec, .-combo_matvec
    .section .note.GNU-stack,"",@progbits
