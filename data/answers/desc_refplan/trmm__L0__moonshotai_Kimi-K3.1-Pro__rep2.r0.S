    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # r12 = number of columns handled by four-wide vectors.
    movq    %rsi, %r12
    andq    $-4, %r12

    # r13 = byte distance between successive rows of A.
    movq    %rdi, %r13
    shlq    $3, %r13

    # All four lanes of ymm0 contain alpha.
    vbroadcastsd %xmm0, %ymm0

    xorl    %r9d, %r9d              # i = 0
    movq    %rcx, %r8               # r8 = &B[0][0]

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # k = i + 1.  If k == m, only scaling is required.
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale_begin

    # rax = &A[k][i] = A + k*m + i.
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[k][0], where k = i + 1.
    leaq    (%r8,%rsi,8), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2       # A[k][i]
    xorl    %ebx, %ebx               # j = 0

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
    jge     .Lnext_k

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar_loop

.Lnext_k:
    incq    %r11
    addq    %r13, %rax               # Next A row, same column i.
    leaq    (%r10,%rsi,8), %r10      # Next B row.
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_begin:
    xorl    %ebx, %ebx               # j = 0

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
    jge     .Lnext_row

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_loop

.Lnext_row:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
