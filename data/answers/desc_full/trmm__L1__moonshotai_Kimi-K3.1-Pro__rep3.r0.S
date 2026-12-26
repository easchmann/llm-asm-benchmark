        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        # r12 = m, r13 = n, r14 = A, r8 = address of B[i][0]
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r8

        # Row strides in bytes.
        shlq    $3, %rdi                # rdi = m * 8
        shlq    $3, %rsi                # rsi = n * 8

        # ymm4 contains alpha in all four lanes; xmm0 retains scalar alpha.
        vbroadcastsd %xmm0, %ymm4

        xorl    %ebx, %ebx              # rbx = i

.Lrow:
        # Number of subdiagonal entries contributing to this row:
        # r11 = m - i - 1.
        movq    %r12, %r11
        subq    %rbx, %r11
        decq    %r11
        jz      .Lscale_setup

        # r9 = &A[i+1][i], r10 = &B[i+1][0].
        leaq    1(%rbx), %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        leaq    (%r14,%rax,8), %r9
        leaq    (%r8,%rsi), %r10

.Lk_loop:
        # For the current k, add A[k][i] * B[k][j] to B[i][j]
        # for every column j.  Future B rows have not yet been modified.
        vbroadcastsd (%r9), %ymm2

        xorl    %ebp, %ebp              # rbp = j
        movq    %r8, %rcx               # &B[i][j]
        movq    %r10, %rdx              # &B[k][j]

.Lacc_vector_test:
        movq    %r13, %rax
        subq    %rbp, %rax              # n - j
        cmpq    $4, %rax
        jb      .Lacc_scalar_test

        vmovupd (%rcx), %ymm1
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $4, %rbp
        addq    $32, %rcx
        addq    $32, %rdx
        jmp     .Lacc_vector_test

.Lacc_scalar_test:
        cmpq    %r13, %rbp
        jae     .Lk_advance

        vmovsd  (%rcx), %xmm1
        vmulsd  (%rdx), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)

        incq    %rbp
        addq    $8, %rcx
        addq    $8, %rdx
        jmp     .Lacc_scalar_test

.Lk_advance:
        addq    %rdi, %r9               # next A[k][i]
        addq    %rsi, %r10              # next B row
        decq    %r11
        jnz     .Lk_loop

.Lscale_setup:
        # Multiply the completed accumulator row by alpha.
        xorl    %ebp, %ebp
        movq    %r8, %rcx

.Lscale_vector_test:
        movq    %r13, %rax
        subq    %rbp, %rax
        cmpq    $4, %rax
        jb      .Lscale_scalar_test

        vmovupd (%rcx), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $4, %rbp
        addq    $32, %rcx
        jmp     .Lscale_vector_test

.Lscale_scalar_test:
        cmpq    %r13, %rbp
        jae     .Lnext_row

        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)

        incq    %rbp
        addq    $8, %rcx
        jmp     .Lscale_scalar_test

.Lnext_row:
        incq    %rbx
        addq    %rsi, %r8
        cmpq    %r12, %rbx
        jb      .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
