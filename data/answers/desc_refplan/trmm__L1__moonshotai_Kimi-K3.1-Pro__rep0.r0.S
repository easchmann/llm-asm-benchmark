    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # Build a four-lane alpha vector, leaving alpha in xmm0's low lane.
    vmovddup    %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm0

    # r12 = n rounded down to a multiple of four.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r9d, %r9d          # i = 0
    movq    %rcx, %r8           # r8 = &B[i][0]

.Lrow_loop:
    leaq    1(%r9), %r11        # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[k][i] = A + 8*(k*m + i).
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[k][0], initially the row below row i.
    leaq    (%r8,%rsi,8), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2
    xorl    %ebx, %ebx          # j = 0

.Lk_vector_loop:
    cmpq    %r12, %rbx
    jge     .Lk_scalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lk_vector_loop

.Lk_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lk_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar_loop

.Lk_done:
    # Advance to the next k without rereading any unused entries of A.
    leaq    (%rax,%rdi,8), %rax
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx          # j = 0

.Lscale_vector_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lrow_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_loop

.Lrow_done:
    leaq    (%r8,%rsi,8), %r8
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
