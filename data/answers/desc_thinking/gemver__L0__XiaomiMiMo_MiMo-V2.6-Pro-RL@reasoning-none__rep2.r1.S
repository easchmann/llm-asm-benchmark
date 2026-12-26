    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* scalar args */
    movsd   %xmm0, %xmm15           /* alpha */
    movsd   %xmm1, %xmm14           /* beta */

    movq    %rdi, %r15              /* n */

    /* stack args */
    movq    16(%rbp), %r10          /* w */
    movq    24(%rbp), %r11          /* x */
    movq    32(%rbp), %r12          /* y */
    movq    40(%rbp), %r13          /* z */

    /* ======== Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ======== */
    xorq    %rbx, %rbx              /* i */

.L1_i:
    cmpq    %r15, %rbx
    jge     .L1_done

    movq    %rbx, %rax
    imulq   %r15, %rax              /* i*n */
    leaq    (%rsi, %rax, 8), %rdi   /* &A[i][0] */

    vbroadcastsd (%rdx, %rbx, 8), %ymm3   /* u1[i] */
    vbroadcastsd (%r8,  %rbx, 8), %ymm4   /* u2[i] */

    xorq    %rax, %rax              /* j */
    movq    %r15, %r14
    andq    $-4, %r14               /* vec limit */

.L1_vec:
    cmpq    %r14, %rax
    jge     .L1_tail

    vmovupd (%rcx, %rax, 8), %ymm5  /* v1[j..] */
    vmovupd (%r9,  %rax, 8), %ymm6  /* v2[j..] */
    vmulpd  %ymm5, %ymm3, %ymm5     /* u1[i]*v1[j..] */
    vmulpd  %ymm6, %ymm4, %ymm6     /* u2[i]*v2[j..] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%rdi, %rax, 8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)

    addq    $4, %rax
    jmp     .L1_vec

.L1_tail:
    cmpq    %r15, %rax
    jge     .L1_next

    movsd   (%rcx, %rax, 8), %xmm5
    mulsd   %xmm3, %xmm5            /* u1[i]*v1[j] */
    movsd   (%r9,  %rax, 8), %xmm6
    mulsd   %xmm4, %xmm6            /* u2[i]*v2[j] */
    addsd   %xmm6, %xmm5
    addsd   (%rdi, %rax, 8), %xmm5
    movsd   %xmm5, (%rdi, %rax, 8)

    incq    %rax
    jmp     .L1_tail

.L1_next:
    incq    %rbx
    jmp     .L1_i

.L1_done:

    /* ======== Loop 2: x[i] += beta * sum_j A[j][i]*y[j] ======== */
    xorq    %rbx, %rbx              /* i */

.L2_i:
    cmpq    %r15, %rbx
    jge     .L2_done

    vpxor   %ymm0, %ymm0, %ymm0     /* acc */
    xorq    %rax, %rax              /* j */
    movq    %r15, %r14
    andq    $-4, %r14

.L2_vec:
    cmpq    %r14, %rax
    jge     .L2_tail

    /* Pull 4 strided values of A[*][i] and y[*]. Assemble using scalars. */
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   (%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    leaq    1(%rax), %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   8(%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    leaq    2(%rax), %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   16(%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    leaq    3(%rax), %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   24(%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    addq    $4, %rax
    jmp     .L2_vec

.L2_tail:
    cmpq    %r15, %rax
    jge     .L2_latch

    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   (%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L2_tail

.L2_latch:
    mulsd   %xmm14, %xmm0           /* * beta */
    addsd   (%r11, %rbx, 8), %xmm0
    movsd   %xmm0, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .L2_i

.L2_done:

    /* ======== Loop 3: x[i] += z[i] ======== */
    xorq    %rbx, %rbx
    movq    %r15, %r14
    andq    $-4, %r14

.L3_vec:
    cmpq    %r14, %rbx
    jge     .L3_tail

    vmovupd (%r11, %rbx, 8), %ymm0
    vaddpd  (%r13, %rbx, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rbx, 8)

    addq    $4, %rbx
    jmp     .L3_vec

.L3_tail:
    cmpq    %r15, %rbx
    jge     .L3_done

    movsd   (%r11, %rbx, 8), %xmm0
    addsd   (%r13, %rbx, 8), %xmm0
    movsd   %xmm0, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .L3_tail

.L3_done:

    /* ======== Loop 4: w[i] += alpha * sum_j A[i][j]*x[j] ======== */
    xorq    %rbx, %rbx              /* i */

.L4_i:
    cmpq    %r15, %rbx
    jge     .L4_done

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rsi, %rax, 8), %rdi   /* &A[i][0] */

    vpxor   %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              /* j */
    movq    %r15, %r14
    andq    $-4, %r14

.L4_vec:
    cmpq    %r14, %rax
    jge     .L4_tail

    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rax
    jmp     .L4_vec

.L4_tail:
    cmpq    %r15, %rax
    jge     .L4_hsum

    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%r11, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L4_tail

.L4_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    mulsd   %xmm15, %xmm0           /* * alpha */
    addsd   (%r10, %rbx, 8), %xmm0
    movsd   %xmm0, (%r10, %rbx, 8)

    incq    %rbx
    jmp     .L4_i

.L4_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
