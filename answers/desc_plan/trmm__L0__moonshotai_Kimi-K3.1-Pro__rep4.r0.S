        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # r12 = m
        movq    %rsi, %r13              # r13 = n
        movq    %rdx, %r14              # r14 = A
        movq    %rcx, %r15              # r15 = B

        leaq    0(,%r12,8), %r8         # r8  = 8*m
        leaq    0(,%r13,8), %r9         # r9  = 8*n

        movq    %r13, %rax
        andq    $-4, %rax
        shlq    $3, %rax                # rax = 8*(n rounded down to multiple of 4)

        vmovddup %xmm0, %xmm5
        vinsertf128 $1, %xmm5, %ymm5, %ymm5  # ymm5 = four copies of alpha

        xorl    %ebx, %ebx              # i = 0
        movq    %r15, %rbp              # rbp = &B[i*n]

.Lrow_loop:
        cmpq    %r12, %rbx
        je      .Ldone

        movq    %r12, %r10
        subq    %rbx, %r10
        decq    %r10                    # r10 = t = m-i-1

        testq   %r10, %r10
        jz      .Lrow_columns

        # r11 = A + 8*((i+1)*m+i)
        leaq    (%r14,%r8), %r11
        movq    %rbx, %rcx
        imulq   %r8, %rcx
        addq    %rcx, %r11
        leaq    (%r11,%rbx,8), %r11

.Lrow_columns:
        xorl    %edi, %edi              # rdi = 8*j

.Lvector_test:
        cmpq    %rax, %rdi
        jae     .Lscalar_test

        vmovupd (%rbp,%rdi), %ymm1

        testq   %r10, %r10
        jz      .Lvector_scale

        movq    %r11, %rsi              # rsi = &A[(i+1)*m+i]
        leaq    (%rbp,%r9), %rdx
        addq    %rdi, %rdx              # rdx = &B[(i+1)*n+j]
        movq    %r10, %rcx

.Lvector_k_loop:
        vbroadcastsd (%rsi), %ymm4
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    %r8, %rsi
        addq    %r9, %rdx
        decq    %rcx
        jnz     .Lvector_k_loop

.Lvector_scale:
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm1, (%rbp,%rdi)

        addq    $32, %rdi
        jmp     .Lvector_test

.Lscalar_test:
        cmpq    %r9, %rdi
        jae     .Lrow_done

        vmovsd  (%rbp,%rdi), %xmm1

        testq   %r10, %r10
        jz      .Lscalar_scale

        movq    %r11, %rsi
        leaq    (%rbp,%r9), %rdx
        addq    %rdi, %rdx
        movq    %r10, %rcx

.Lscalar_k_loop:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        addq    %r8, %rsi
        addq    %r9, %rdx
        decq    %rcx
        jnz     .Lscalar_k_loop

.Lscalar_scale:
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbp,%rdi)

        addq    $8, %rdi
        jmp     .Lscalar_test

.Lrow_done:
        addq    %r9, %rbp
        incq    %rbx
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
