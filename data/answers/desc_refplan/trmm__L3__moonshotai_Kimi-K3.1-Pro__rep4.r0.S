    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    # r12 = number of columns handled by the four-wide vector loop.
    movq    %rsi, %r12
    andq    $-4, %r12

    # Keep alpha broadcast in ymm0; its low scalar lane also remains alpha.
    vbroadcastsd %xmm0, %ymm0

    xorl    %r9d, %r9d              # i = 0
    movq    %rcx, %r8               # r8 = &B[0][0]

.Lrow_loop:
    # Start with k = i + 1.  If k == m, this row only needs scaling.
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[k][i]
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[k][0]
    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2       # A[k][i]
    xorl    %ebx, %ebx               # j = 0

.Lk_vector:
    cmpq    %r12, %rbx
    jge     .Lk_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lk_vector

.Lk_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar

.Lnext_k:
    incq    %r11
    leaq    (%rax,%rdi,8), %rax      # next A row, same column i
    leaq    (%r10,%rsi,8), %r10      # next B row
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx               # j = 0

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
    jge     .Lnext_i

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar

.Lnext_i:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8        # advance to B row i + 1
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
