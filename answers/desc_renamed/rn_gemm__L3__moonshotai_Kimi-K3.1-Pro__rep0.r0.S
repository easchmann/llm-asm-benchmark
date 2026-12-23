.text
.globl blend_product
.type blend_product, @function

blend_product:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in registers that survive the loop setup.
    movq    %rdi, %rbx              # current P column
    movq    %rsi, %r12              # U base
    movq    %rdx, %r13              # current V column
    movq    %rcx, %r14              # rows
    movq    %r8,  %rbp              # columns remaining
    movq    %r9,  %r15              # inner

    leaq    (,%r14,8), %r8          # row stride in bytes
    leaq    (,%r15,8), %r9          # V column stride in bytes

    vbroadcastsd %xmm0, %ymm15      # s
    vbroadcastsd %xmm1, %ymm14      # t

.Lcolumn_loop:
    movq    %rbx, %rsi              # current P element
    movq    %r12, %r11              # U element for k = 0, current i
    movq    %r14, %rcx              # rows remaining in this column

.Lvector_row_test:
    cmpq    $4, %rcx
    jb      .Lscalar_row_test

    # Compute four dot products, preserving their k iteration order.
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulated matrix products
    movq    %r15, %r10              # k counter
    movq    %r13, %rdx              # V[k, current column]
    movq    %r11, %rax              # U[current i, k]

.Lvector_inner_loop:
    vbroadcastsd (%rdx), %ymm1
    vmulpd  (%rax), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    %r8, %rax               # next U column, same four rows
    addq    $8, %rdx                # next V row
    decq    %r10
    jne     .Lvector_inner_loop

    vmovupd (%rsi), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1    # t * old P
    vmulpd  %ymm15, %ymm0, %ymm0    # s * (U * V)
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rsi)

    addq    $32, %rsi
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lvector_row_test

.Lscalar_row_test:
    testq   %rcx, %rcx
    je      .Lcolumn_done

.Lscalar_row_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %r10
    movq    %r13, %rdx
    movq    %r11, %rax

.Lscalar_inner_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rax), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    %r8, %rax
    addq    $8, %rdx
    decq    %r10
    jne     .Lscalar_inner_loop

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi
    addq    $8, %r11
    decq    %rcx
    jne     .Lscalar_row_loop

.Lcolumn_done:
    addq    %r8, %rbx               # next P column
    addq    %r9, %r13               # next V column
    decq    %rbp
    jne     .Lcolumn_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size blend_product, .-blend_product
.section .note.GNU-stack,"",@progbits
