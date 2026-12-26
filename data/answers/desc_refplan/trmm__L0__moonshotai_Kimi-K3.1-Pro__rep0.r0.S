    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # r12 = n rounded down to a multiple of four.
    movq    %rsi, %r12
    andq    $-4, %r12

    # Keep alpha broadcast in ymm0; its low lane remains scalar alpha.
    vbroadcastsd %xmm0, %ymm0

    xorl    %r9d, %r9d              # i = 0
    movq    %rcx, %r8               # r8 = &B[i][0]

.Lrow:
    leaq    1(%r9), %r11            # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_begin

    # rax = &A[k][i], r10 = &B[k][0].
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2       # A[k][i]
    xorl    %ebx, %ebx               # j = 0

.Lk_vector_test:
    cmpq    %r12, %rbx
    jge     .Lk_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lk_vector_test

.Lk_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lk_next

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  (%r10,%rbx,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar_test

.Lk_next:
    leaq    (%rax,%rdi,8), %rax      # Advance A by one row.
    leaq    (%r10,%rsi,8), %r10      # Advance B by one row.
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_begin:
    xorl    %ebx, %ebx               # j = 0

.Lscale_vector_test:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar_test

    vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lnext_row

    vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_test

.Lnext_row:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8
    cmpq    %rdi, %r9
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
