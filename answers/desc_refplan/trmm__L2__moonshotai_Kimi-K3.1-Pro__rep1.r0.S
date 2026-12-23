.text
.globl trmm
.type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # ymm0 = alpha in all four lanes; xmm0 still contains alpha.
    vbroadcastsd %xmm0, %ymm0

    # r12 = largest multiple of 4 not exceeding n.
    movq    %rsi, %r12
    andq    $-4, %r12

    # r8 = &B[0][0], rcx = row stride of A in bytes.
    movq    %rcx, %r8
    movq    %rdi, %rcx
    shlq    $3, %rcx

    xorl    %r9d, %r9d              # i = 0

.Lrow_loop:
    # Rows k > i have not yet been overwritten.
    leaq    1(%r9), %r11            # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[i+1][i].
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[i+1][0].
    leaq    (%r8,%rsi,8), %r10

.Lk_loop:
    # ymm2/xmm2 = A[k][i].
    vbroadcastsd (%rax), %ymm2
    xorl    %ebx, %ebx              # j = 0

    cmpq    %r12, %rbx
    jge     .Lk_scalar_test

.Lk_vector_loop:
    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lk_vector_loop

.Lk_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

.Lk_scalar_loop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lk_scalar_loop

.Lnext_k:
    incq    %r11
    addq    %rcx, %rax              # Advance to A[k+1][i].
    leaq    (%r10,%rsi,8), %r10     # Advance to B row k+1.
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    # Multiply the completed result row by alpha.
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscale_scalar_test

.Lscale_vector_loop:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lscale_vector_loop

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lrow_done

.Lscale_scalar_loop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscale_scalar_loop

.Lrow_done:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
