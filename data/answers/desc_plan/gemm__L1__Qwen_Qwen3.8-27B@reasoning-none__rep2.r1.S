    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    /* 8 pushes = 64 bytes */
    movq    64(%rsp), %r12      /* A */
    movq    72(%rsp), %rbp      /* B */
    movq    %rdi, %r13          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */
    movsd   %rcx, %xmm12        /* alpha */
    movsd   %r8,  %xmm13        /* beta */

    /* i = 0, in %r10 */
    xorq    %r10, %r10

.Li_loop:
    cmpq    %r13, %r10
    jge     .Lend_i

    /* Scale C[i][*] by beta: j = 0 to nj-1 */
    xorq    %r11, %r11          /* j */

.Lbeta_loop:
    cmpq    %r14, %r11
    jge     .Lk_start

    /* idx = i*nj + j */
    movq    %r10, %r8
    imulq   %r14, %r8
    addq    %r11, %r8
    salq    $3, %r8
    leaq    (%r9, %r8), %r8

    movsd   (%r8), %xmm0
    mulsd   %xmm13, %xmm0, %xmm0
    movsd   %xmm0, (%r8)

    incq    %r11
    jmp     .Lbeta_loop

.Lk_start:
    /* k = 0, in %r11 */
    xorq    %r11, %r11

.Lk_loop:
    cmpq    %r15, %r11
    jge     .Lnext_i

    /* a_ik = A[i][k]: idx_a = i*nk + k */
    movq    %r10, %r8
    imulq   %r15, %r8
    addq    %r11, %r8
    salq    $3, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm14       /* a_ik */

    /* j = 0 to nj-1 */
    xorq    %r10, %r10          /* reuse r10 as j, will restore i later? No, I need i. */
    /* Let me use a different register. I have %r10 used for i. Let me use %r8 for j? No, r8 is used. */
    /* Let me just use %r11 for k and %r10 for i, and I need a j. Let me use the stack or recompute. */
    /* For simplicity, let me just do it with recomputation. */
    xorq    %r8, %r8            /* j = 0, using r8 */

.Lj_loop:
    cmpq    %r14, %r8
    jge     .Lk_done

    /* C[i][j]: idx_c = i*nj + j */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %rax

    /* B[k][j]: idx_b = k*nj + j */
    movq    %r11, %rbx
    imulq   %r14, %rbx
    addq    %r8, %rbx
    salq    $3, %rbx
    leaq    (%rbp, %rbx), %rbx

    movsd   (%rbx), %xmm0       /* B[k][j] */
    mulsd   %xmm14, %xmm0, %xmm0 /* a_ik * B */
    mulsd   %xmm12, %xmm0, %xmm0 /* alpha * a_ik * B */
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rax)

    incq    %r8
    jmp     .Lj_loop

.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Lend_i:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
