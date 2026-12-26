    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # Replicate alpha in all four lanes of ymm0.  Its low lane remains
    # available in xmm0 for the scalar tails.
    vunpcklpd       %xmm0, %xmm0, %xmm0
    vinsertf128     $1, %xmm0, %ymm0, %ymm0

    movq    %rsi, %r12              # r12 = n rounded down to a multiple of 4
    andq    $-4, %r12
    xorl    %r9d, %r9d              # r9 = i
    movq    %rcx, %r8               # r8 = &B[i][0], initially &B[0][0]

.Louter_test:
    cmpq    %rdi, %r9
    jge     .Ldone

    # k starts at i+1.  If there are no rows below row i, only scale it.
    leaq    1(%r9), %r11            # r11 = k
    cmpq    %rdi, %r11
    jge     .Lscale_setup

    # rax = &A[i+1][i] = A + 8*((i+1)*m + i).
    movq    %rdi, %rax
    imulq   %r9, %rax
    addq    %r9, %rax
    addq    %rdi, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[i+1][0].
    leaq    (%r8,%rsi,8), %r10

.Lk_loop:
    # Broadcast A[k][i]; advancing rax by 8*m selects the next row of A.
    vbroadcastsd    (%rax), %ymm2
    xorl    %ebx, %ebx              # rbx = j

.Lupdate_vector_test:
    cmpq    %r12, %rbx
    jae     .Lupdate_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lupdate_vector_test

.Lupdate_scalar_test:
    cmpq    %rsi, %rbx
    jae     .Lnext_k

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lupdate_scalar_test

.Lnext_k:
    incq    %r11
    leaq    (%rax,%rdi,8), %rax     # next A[k][i]
    leaq    (%r10,%rsi,8), %r10     # next row of B
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_setup:
    xorl    %ebx, %ebx              # j = 0

.Lscale_vector_test:
    cmpq    %r12, %rbx
    jae     .Lscale_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jae     .Lnext_row

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_test

.Lnext_row:
    leaq    (%r8,%rsi,8), %r8       # advance to the next row of B
    incq    %r9
    jmp     .Louter_test

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
