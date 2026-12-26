    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # Keep alpha in every vector lane; its low scalar lane is unchanged.
    vbroadcastsd %xmm0, %ymm0

    # r12 is the end of the four-column vector portion.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r9d, %r9d          # i = 0
    movq    %rcx, %r8           # r8 = &B[0][0]

.Lrow_loop:
    # The first contributing row below the diagonal is k = i + 1.
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[i+1][i].
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[i+1][0].
    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2   # A[k][i]
    xorl    %ebx, %ebx           # j = 0

.Laccum_vector:
    cmpq    %r12, %rbx
    jge     .Laccum_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Laccum_vector

.Laccum_scalar:
    cmpq    %rsi, %rbx
    jge     .Laccum_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Laccum_scalar

.Laccum_done:
    # Advance to A[k+1][i] and B row k+1.
    leaq    (%rax,%rdi,8), %rax
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx           # j = 0

.Lscale_vector:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_row

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar

.Lnext_row:
    leaq    (%r8,%rsi,8), %r8    # Next row of B
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
