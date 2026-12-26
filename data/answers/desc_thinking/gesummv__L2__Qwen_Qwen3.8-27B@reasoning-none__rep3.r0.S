    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Args:
    #   %rdi = n
    #   %rsi = alpha
    #   %rdx = beta
    #   %rcx = A
    #   %r8  = B
    #   %r9  = tmp
    #   [rsp+8] = x
    #   [rsp+16] = y

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Stack layout after 7 pushes (56 bytes):
    # [rsp+56+8]  = x  -> [rsp+64]
    # [rsp+56+16] = y  -> [rsp+72]

    movq    64(%rsp), %r12     # x
    movq    72(%rsp), %r10     # y

    movq    %rdi, %r14         # n
    movsd   %rsi, %xmm1        # alpha
    movsd   %rdx, %xmm2        # beta
    movq    %rcx, %r15         # A
    movq    %r8,  %r13         # B
    movq    %r9,  %r11         # tmp

    testq   %r14, %r14
    je      .Lret

    # Compute n*8 for pointer advancement
    leaq    (%r14, %r14, 7), %r8   # r8 = 8*n

    # Row pointer for A
    movq    %r15, %rax       # a_ptr
    # Row pointer for B
    movq    %r13, %rcx       # b_ptr

    # Row index (for indexing tmp and y)
    xorq    %rdx, %rdx       # i = 0

.Lrow_loop:
    # Compute ax = dot(A_row, x), bx = dot(B_row, x)
    xorps   %xmm3, %xmm3     # ax = 0
    xorps   %xmm4, %xmm4     # bx = 0

    movq    %r14, %rsi       # j = 0
.Lcol_loop:
    cmpq    %r14, %rsi
    jge     .Lrow_done

    movsd   (%rax, %rsi, 8), %xmm5    # A[i][j]
    movsd   (%r12, %rsi, 8), %xmm6    # x[j]
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    movsd   (%rcx, %rsi, 8), %xmm5    # B[i][j]
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    incq    %rsi
    jmp     .Lcol_loop

.Lrow_done:
    # tmp[i] = ax
    movsd   %xmm3, (%r11, %rdx, 8)
    # y[i] = alpha * ax + beta * bx
    vaddsd  %xmm4, %xmm4, %xmm5    # temp = bx (just to have it, actually we need alpha*ax + beta*bx)
    vmulsd  %xmm1, %xmm3, %xmm5    # xmm5 = alpha * ax
    vmulsd  %xmm2, %xmm4, %xmm6    # xmm6 = beta * bx
    vaddsd  %xmm6, %xmm5, %xmm5    # xmm5 = alpha*ax + beta*bx
    movsd   %xmm5, (%r10, %rdx, 8) # y[i] = ...

    # Advance to next row
    addq    $8, %rdx             # i++  (in element index)
    addq    %r8, %rax            # a_ptr += 8*n
    addq    %r8, %rcx            # b_ptr += 8*n

    cmpq    %r14, %rdx
    jl      .Lrow_loop

.Lret:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
