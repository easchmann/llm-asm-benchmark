    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # Broadcast alpha; its low scalar lane remains available in xmm0.
    vbroadcastsd %xmm0, %ymm0

    # r8 = current row of B, rcx = row stride of B in bytes.
    movq    %rcx, %r8
    movq    %rsi, %rcx
    salq    $3, %rcx

    # r12 = largest multiple of four not exceeding n.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r9d, %r9d              # i = 0

.Lrow_loop:
    leaq    1(%r9), %r11            # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_row             # No rows below row i.

    # rax = &A[i+1][i].
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[i+1][0].
    leaq    (%r8,%rcx), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2      # A[k][i]
    xorl    %ebx, %ebx              # j = 0

.Lsum_vector_loop:
    cmpq    %r12, %rbx
    jae     .Lsum_scalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lsum_vector_loop

.Lsum_scalar_loop:
    cmpq    %rsi, %rbx
    jae     .Lsum_columns_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  (%r10,%rbx,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lsum_scalar_loop

.Lsum_columns_done:
    incq    %r11
    leaq    (%rax,%rdi,8), %rax     # Advance A by one row.
    addq    %rcx, %r10              # Advance B by one row.
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx              # j = 0

.Lscale_vector_loop:
    cmpq    %r12, %rbx
    jae     .Lscale_scalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rbx
    jae     .Lrow_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_loop

.Lrow_done:
    incq    %r9
    addq    %rcx, %r8
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
