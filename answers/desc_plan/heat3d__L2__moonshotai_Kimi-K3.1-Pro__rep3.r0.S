        .section .rodata
        .p2align 3
.LC125:
        .double 0.125

        .text
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save the time-step count and the two array bases. */
        movq    %rdi, %r15
        movq    %rdx, %r8
        movq    %rcx, %r9

        /* m = n - 2, R = 8*n, P = 8*n*n. */
        leaq    -2(%rsi), %r13
        movq    %rsi, %r12
        shlq    $3, %r12
        movq    %r12, %rbp
        imulq   %rsi, %rbp

        /* V = 8 * (m rounded down to a multiple of four). */
        movq    %r13, %rbx
        andq    $-4, %rbx
        shlq    $3, %rbx

        vbroadcastsd .LC125(%rip), %ymm8

.Ltime_step:
        movl    $2, %r14d

.Lpass:
        /* S = source(1,1,1), D = destination(1,1,1). */
        leaq    8(%r8,%r12), %rsi
        addq    %rbp, %rsi
        leaq    8(%r9,%r12), %rdi
        addq    %rbp, %rdi

        movq    %r13, %r10

.Li_loop:
        movq    %r13, %r11

.Lj_loop:
        movq    %rsi, %rdx
        movq    %rdi, %rcx

        testq   %rbx, %rbx
        je      .Lscalar_setup

        leaq    (%rsi,%rbx), %rax

.Lvector_loop:
        vmovupd (%rdx), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1

        /* i-1 neighbor. */
        subq    %rbp, %rdx
        vmovupd (%rdx), %ymm2
        addq    %rbp, %rdx
        vaddpd  %ymm2, %ymm1, %ymm1

        /* i+1 neighbor. */
        vmovupd (%rdx,%rbp), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        /* j-1 neighbor. */
        subq    %r12, %rdx
        vmovupd (%rdx), %ymm2
        addq    %r12, %rdx
        vaddpd  %ymm2, %ymm1, %ymm1

        /* j+1 neighbor. */
        vmovupd (%rdx,%r12), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        /* k-1 and k+1 neighbors. */
        vmovupd -8(%rdx), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 8(%rdx), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $32, %rdx
        addq    $32, %rcx
        cmpq    %rax, %rdx
        jne     .Lvector_loop

.Lscalar_setup:
        leaq    (%rsi,%r13,8), %rax
        cmpq    %rax, %rdx
        je      .Lrow_done

.Lscalar_loop:
        vmovsd  (%rdx), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        /* i-1 neighbor. */
        subq    %rbp, %rdx
        vmovsd  (%rdx), %xmm2
        addq    %rbp, %rdx
        vaddsd  %xmm2, %xmm1, %xmm1

        /* i+1 neighbor. */
        vmovsd  (%rdx,%rbp), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        /* j-1 neighbor. */
        subq    %r12, %rdx
        vmovsd  (%rdx), %xmm2
        addq    %r12, %rdx
        vaddsd  %xmm2, %xmm1, %xmm1

        /* j+1 neighbor. */
        vmovsd  (%rdx,%r12), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        /* k-1 and k+1 neighbors. */
        vmovsd  -8(%rdx), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  8(%rdx), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        vmulsd  %xmm8, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)

        addq    $8, %rdx
        addq    $8, %rcx
        cmpq    %rax, %rdx
        jne     .Lscalar_loop

.Lrow_done:
        addq    %r12, %rsi
        addq    %r12, %rdi
        decq    %r11
        jne     .Lj_loop

        /* Skip the two boundary rows between interior planes. */
        leaq    (%rsi,%r12,2), %rsi
        leaq    (%rdi,%r12,2), %rdi
        decq    %r10
        jne     .Li_loop

        /* Exchange source and destination for the next pass. */
        movq    %r8, %rax
        movq    %r9, %r8
        movq    %rax, %r9

        decq    %r14
        jne     .Lpass

        decq    %r15
        jne     .Ltime_step

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
