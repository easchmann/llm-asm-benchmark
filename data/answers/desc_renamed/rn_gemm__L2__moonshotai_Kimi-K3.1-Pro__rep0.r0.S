    .text
    .globl blend_product
    .type  blend_product, @function

blend_product:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = P, rsi = U, rdx = V
    # rcx = rows, r8 = cols, r9 = inner
    # xmm0 = s, xmm1 = t

    movq    %rdi, %r13              # r13 = current P column
    movq    %rdx, %r12              # r12 = current V column

    movq    %rcx, %r10
    salq    $3, %r10                # r10 = rows * 8, U/P column stride

    movq    %r9, %rdi
    salq    $3, %rdi                # rdi = inner * 8, V column stride

    vbroadcastsd %xmm0, %ymm4       # ymm4 = {s,s,s,s}
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {t,t,t,t}

.Lcolumn_loop:
    movq    %rsi, %r15              # U at row 0 of the current row block
    movq    %r13, %rbx              # P at row 0 of the current row block

    movq    %rcx, %r14
    shrq    $2, %r14                # number of four-row blocks
    testq   %r14, %r14
    jz      .Lscalar_tail_setup

    .p2align 4
.Lvector_row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # dot-product accumulator

    movq    %r15, %rax              # walking U pointer
    movq    %r12, %rdx              # walking V pointer
    movq    %r9, %r11               # k = inner

    .p2align 4
.Lvector_inner_loop:
    vmovupd (%rax), %ymm3           # four U rows in column k
    vbroadcastsd (%rdx), %ymm0      # V(k,j) in all four lanes
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    %r10, %rax              # next U column, same four rows
    addq    $8, %rdx                # next row of V
    decq    %r11
    jnz     .Lvector_inner_loop

    vmulpd  %ymm4, %ymm2, %ymm2     # s * (U*V)
    vmovupd (%rbx), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3     # t * P
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx)

    addq    $32, %r15               # advance four rows
    addq    $32, %rbx
    decq    %r14
    jnz     .Lvector_row_loop

.Lscalar_tail_setup:
    movq    %rcx, %r14
    andq    $3, %r14                # remaining 0--3 rows
    testq   %r14, %r14
    jz      .Lnext_column

    .p2align 4
.Lscalar_row_loop:
    vxorpd  %xmm2, %xmm2, %xmm2

    movq    %r15, %rax
    movq    %r12, %rdx
    movq    %r9, %r11

    .p2align 4
.Lscalar_inner_loop:
    vmovsd  (%rax), %xmm3
    vmulsd  (%rdx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    %r10, %rax
    addq    $8, %rdx
    decq    %r11
    jnz     .Lscalar_inner_loop

    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  (%rbx), %xmm5, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)

    addq    $8, %r15
    addq    $8, %rbx
    decq    %r14
    jnz     .Lscalar_row_loop

.Lnext_column:
    addq    %r10, %r13              # next P column
    addq    %rdi, %r12              # next V column
    decq    %r8
    jnz     .Lcolumn_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size blend_product, .-blend_product
    .section .note.GNU-stack,"",@progbits
