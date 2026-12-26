        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        # Broadcast alpha to all four lanes of ymm0.  The low lane of
        # xmm0 remains alpha for the scalar loops.
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        movq    %rsi, %r12              # r12 = n & -4
        andq    $-4, %r12
        xorl    %r9d, %r9d              # i = 0
        movq    %rcx, %r8               # r8 = &B[i][0], initially row 0

.Lrow_loop:
        leaq    1(%r9), %r11            # k = i + 1
        cmpq    %rdi, %r11
        jge     .Lscale_setup

        # r10 = &B[i+1][0]
        leaq    (%r8,%rsi,8), %r10

        # rax = &A[i+1][i] = A + 8*((i+1)*m + i)
        movq    %r11, %rax
        imulq   %rdi, %rax
        addq    %r9, %rax
        leaq    (%rdx,%rax,8), %rax

.Lk_loop:
        vbroadcastsd    (%rax), %ymm2   # A[k][i]
        xorl    %ebx, %ebx              # j = 0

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
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)

        incq    %rbx
        jmp     .Lk_scalar_test

.Lk_next:
        # Advance to A[k+1][i] and B row k+1.
        leaq    (%rax,%rdi,8), %rax
        leaq    (%r10,%rsi,8), %r10
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lk_loop

.Lscale_setup:
        xorl    %ebx, %ebx              # j = 0

.Lscale_vector_test:
        cmpq    %r12, %rbx
        jge     .Lscale_scalar_test

        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)

        addq    $4, %rbx
        jmp     .Lscale_vector_test

.Lscale_scalar_test:
        cmpq    %rsi, %rbx
        jge     .Lrow_next

        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)

        incq    %rbx
        jmp     .Lscale_scalar_test

.Lrow_next:
        leaq    (%r8,%rsi,8), %r8       # Advance to the next B row
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Lrow_loop

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
