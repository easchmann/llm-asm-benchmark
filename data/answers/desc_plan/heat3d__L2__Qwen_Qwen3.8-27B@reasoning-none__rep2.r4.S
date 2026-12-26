    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          /* tsteps */
    movq    %rsi, %r14          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */

    /* r10 = 8*n (j_stride) */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10

    /* r9 = 8*n*n (i_stride) */
    movq    %r14, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r9

    /* r8 = n - 2 */
    leaq    -2(%r14), %r8

    /* Build 0.125 into ymm15 */
    movq    $0x3FC0000000000000, %rax
    movq    %rax, %xmm0
    vinsertf128 $1, %xmm0, %ymm15, %ymm15
    vshufpd   $0x44, %xmm0, %ymm15, %ymm15
    /* Now ymm15 has 8 copies of 0.125 */

    testq   %r15, %r15
    jz      .Lend

.Ltime_loop:
    /* ---- Substep 1: read A (r12), write B (r13) ---- */

    /* i_offset for i=1: (n*n + n + 1) * 8 = i_stride + j_stride + 8 */
    movq    %r9, %r11
    addq    %r10, %r11
    addq    $8,   %r11

    movl    $1, %edi
.Li_loop:
    leaq    (%r12, %r11), %rdx
    leaq    (%r13, %r11), %rcx
    movl    $1, %esi
.Lj_loop:
    movq    %rdx, %rbx
    movq    %rcx, %rbp
    movl    $1, %eax
.Lk_loop:
    /* Check if we can do vector (8 elements): r8 >= eax + 7 */
    leaq    7(%rax), %r10
    cmpq    %r8, %r10
    jge     .Lk_vector

    .Lk_scalar:
    .Lscalar_inner:
        cmpq    %rax, %r8
        jg      .Lk_done

        movsd   (%rbx),       %xmm0
        leaq    (%rbx,%r9), %r10
        movsd   (%r10),       %xmm1
        leaq    (%rbx,%r9,-1), %r10
        movsd   (%r10),       %xmm2
        leaq    (%rbx,%r10,1), %r10
        movsd   (%r10),       %xmm3
        leaq    (%rbx,%r10,-1), %r10
        movsd   (%r10),       %xmm4
        movsd   8(%rbx),      %xmm5
        movsd   -8(%rbx),     %xmm6

        addsd   %xmm2, %xmm1
        subsd   %xmm0, %xmm1
        subsd   %xmm0, %xmm1

        addsd   %xmm4, %xmm3
        subsd   %xmm0, %xmm3
        subsd   %xmm0, %xmm3

        addsd   %xmm6, %xmm5
        subsd   %xmm0, %xmm5
        subsd   %xmm0, %xmm5

        addsd   %xmm3, %xmm1
        addsd   %xmm5, %xmm1

        /* 0.125 * sum */
        movsd   %ymm15, %xmm8
        mulsd   %xmm8, %xmm1

        movsd   %xmm0, %xmm7
        addsd   %xmm1, %xmm7
        movsd   %xmm7, (%rbp)

        addq    $8, %rbx
        addq    $8, %rbp
        addl    $1, %eax
        jmp     .Lscalar_inner

    .Lk_done:
    .Lk_cont:
        cmpq    %rax, %r8
        jle     .Lk_loop

    addl    $1, %esi
    addq    %r10, %rdx
    addq    %r10, %rcx
    cmpq    %r8, %rsi
    jle     .Lj_loop

    addl    $1, %edi
    addq    %r9, %r11
    cmpq    %r8, %rdi
    jle     .Li_loop

    .Lk_vector:
    .Lvector_inner:
        cmpq    %rax, %r8
        jg      .Lk_done_v

        vmovupd (%rbx),       %ymm0
        leaq    (%rbx,%r9), %r10
        vmovupd (%r10),       %ymm1
        leaq    (%rbx,%r9,-1), %r10
        vmovupd (%r10),       %ymm2
        leaq    (%rbx,%r10,1), %r10
        vmovupd (%r10),       %ymm3
        leaq    (%rbx,%r10,-1), %r10
        vmovupd (%r10),       %ymm4
        vmovupd 8(%rbx),      %ymm5
        vmovupd -8(%rbx),     %ymm6

        vaddpd  %ymm2, %ymm1, %ymm7
        vsubpd  %ymm0, %ymm7, %ymm7
        vsubpd  %ymm0, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm3, %ymm8
        vsubpd  %ymm0, %ymm8, %ymm8
        vsubpd  %ymm0, %ymm8, %ymm8

        vaddpd  %ymm6, %ymm5, %ymm9
        vsubpd  %ymm0, %ymm9, %ymm9
        vsubpd  %ymm0, %ymm9, %ymm9

        vaddpd  %ymm8, %ymm7, %ymm10
        vaddpd  %ymm9, %ymm10, %ymm10

        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm0, %ymm10, %ymm10

        vmovupd %ymm10, (%rbp)

        addq    $64, %rbx
        addq    $64, %rbp
        addl    $8, %eax
        jmp     .Lvector_inner

    .Lk_done_v:
    jmp     .Lk_cont

    /* ---- Substep 2: read B (r13), write A (r12) ---- */

    /* Reset i_offset for i=1 */
    movq    %r9, %r11
    addq    %r10, %r11
    addq    $8,   %r11

    movl    $1, %edi
.Li_loop2:
    leaq    (%r13, %r11), %rdx
    leaq    (%r12, %r11), %rcx
    movl    $1, %esi
.Lj_loop2:
    movq    %rdx, %rbx
    movq    %rcx, %rbp
    movl    $1, %eax
.Lk_loop2:
    leaq    7(%rax), %r10
    cmpq    %r8, %r10
    jge     .Lk_vector2

    .Lk_scalar2:
    .Lscalar_inner2:
        cmpq    %rax, %r8
        jg      .Lk_done2

        movsd   (%rbx),       %xmm0
        leaq    (%rbx,%r9), %r10
        movsd   (%r10),       %xmm1
        leaq    (%rbx,%r9,-1), %r10
        movsd   (%r10),       %xmm2
        leaq    (%rbx,%r10,1), %r10
        movsd   (%r10),       %xmm3
        leaq    (%rbx,%r10,-1), %r10
        movsd   (%r10),       %xmm4
        movsd   8(%rbx),      %xmm5
        movsd   -8(%rbx),     %xmm6

        addsd   %xmm2, %xmm1
        subsd   %xmm0, %xmm1
        subsd   %xmm0, %xmm1

        addsd   %xmm4, %xmm3
        subsd   %xmm0, %xmm3
        subsd   %xmm0, %xmm3

        addsd   %xmm6, %xmm5
        subsd   %xmm0, %xmm5
        subsd   %xmm0, %xmm5

        addsd   %xmm3, %xmm1
        addsd   %xmm5, %xmm1

        movsd   %ymm15, %xmm8
        mulsd   %xmm8, %xmm1

        movsd   %xmm0, %xmm7
        addsd   %xmm1, %xmm7
        movsd   %xmm7, (%rbp)

        addq    $8, %rbx
        addq    $8, %rbp
        addl    $1, %eax
        jmp     .Lscalar_inner2

    .Lk_done2:
    .Lk_cont2:
        cmpq    %rax, %r8
        jle     .Lk_loop2

    addl    $1, %esi
    addq    %r10, %rdx
    addq    %r10, %rcx
    cmpq    %r8, %rsi
    jle     .Lj_loop2

    addl    $1, %edi
    addq    %r9, %r11
    cmpq    %r8, %rdi
    jle     .Li_loop2

    .Lk_vector2:
    .Lvector_inner2:
        cmpq    %rax, %r8
        jg      .Lk_done_v2

        vmovupd (%rbx),       %ymm0
        leaq    (%rbx,%r9), %r10
        vmovupd (%r10),       %ymm1
        leaq    (%rbx,%r9,-1), %r10
        vmovupd (%r10),       %ymm2
        leaq    (%rbx,%r10,1), %r10
        vmovupd (%r10),       %ymm3
        leaq    (%rbx,%r10,-1), %r10
        vmovupd (%r10),       %ymm4
        vmovupd 8(%rbx),      %ymm5
        vmovupd -8(%rbx),     %ymm6

        vaddpd  %ymm2, %ymm1, %ymm7
        vsubpd  %ymm0, %ymm7, %ymm7
        vsubpd  %ymm0, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm3, %ymm8
        vsubpd  %ymm0, %ymm8, %ymm8
        vsubpd  %ymm0, %ymm8, %ymm8

        vaddpd  %ymm6, %ymm5, %ymm9
        vsubpd  %ymm0, %ymm9, %ymm9
        vsubpd  %ymm0, %ymm9, %ymm9

        vaddpd  %ymm8, %ymm7, %ymm10
        vaddpd  %ymm9, %ymm10, %ymm10

        vmulpd  %ymm15, %ymm10, %ymm10
        vaddpd  %ymm0, %ymm10, %ymm10

        vmovupd %ymm10, (%rbp)

        addq    $64, %rbx
        addq    $64, %rbp
        addl    $8, %eax
        jmp     .Lvector_inner2

    .Lk_done_v2:
    jmp     .Lk_cont2

    decq    %r15
    jnz     .Ltime_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
