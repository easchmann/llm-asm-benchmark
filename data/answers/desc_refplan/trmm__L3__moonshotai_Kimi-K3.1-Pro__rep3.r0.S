    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # r8 = &B[0][0]; rcx is repurposed as the byte stride 8*m in A.
    movq    %rcx, %r8
    leaq    (,%rdi,8), %rcx

    # r12 = largest multiple of 4 not exceeding n.
    movq    %rsi, %r12
    andq    $-4, %r12

    # Broadcast alpha to ymm0 while retaining alpha in the low lane of xmm0.
    vunpcklpd       %xmm0, %xmm0, %xmm0
    vinsertf128     $1, %xmm0, %ymm0, %ymm0

    xorl    %r9d, %r9d                  # i = 0

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # k = i + 1; rows k > i are still unmodified.
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # r10 = &B[k][0].
    leaq    (%r8,%rsi,8), %r10

    # rax = &A[k][i] = A + 8*(k*m + i).
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

.Lk_loop:
    vbroadcastsd    (%rax), %ymm2       # A[k][i]
    xorl    %ebx, %ebx                  # j = 0

.Laccum_vector_test:
    cmpq    %r12, %rbx
    jge     .Laccum_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3         # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4        # B[k][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Laccum_vector_test

.Laccum_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r8,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Laccum_scalar_test

.Lnext_k:
    addq    %rcx, %rax                  # &A[k+1][i]
    leaq    (%r10,%rsi,8), %r10         # &B[k+1][0]
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx                  # j = 0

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
    leaq    (%r8,%rsi,8), %r8           # &B[i+1][0]
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
