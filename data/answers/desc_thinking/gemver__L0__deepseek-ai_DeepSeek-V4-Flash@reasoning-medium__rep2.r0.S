    .file "gemver.S"
    .text
    .globl gemver
    .type gemver, @function

gemver:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    /* Save arguments */
    movq    %rdi, %r12               /* n */
    movsd   %xmm0, -8(%rbp)          /* alpha */
    movsd   %xmm1, -16(%rbp)         /* beta */
    movq    %rcx, -72(%rbp)          /* original A */
    movq    %r8, %r14                /* u1 */
    movq    %r9, %r15                /* v1 */

    /* Load stack arguments */
    movq    16(%rbp), %rbx
    movq    24(%rbp), %rdx
    movq    32(%rbp), %rcx
    movq    40(%rbp), %r8
    movq    48(%rbp), %r9
    movq    56(%rbp), %r10

    /* Store them in local slots */
    movq    %rbx, -24(%rbp)          /* u2 */
    movq    %rdx, -32(%rbp)          /* v2 */
    movq    %rcx, -40(%rbp)          /* w */
    movq    %r8, -48(%rbp)           /* x */
    movq    %r9, -56(%rbp)           /* y */
    movq    %r10, -64(%rbp)          /* z */

    /* First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movq    -72(%rbp), %r13          /* A base */
    movq    -24(%rbp), %r10          /* u2 */
    movq    -32(%rbp), %r11          /* v2 */

    xorl    %ebx, %ebx               /* i = 0 */
.L_loop1_i:
    cmpq    %r12, %rbx
    jge     .L_loop1_end

    movsd   (%r14,%rbx,8), %xmm2     /* u1[i] */
    movsd   (%r10,%rbx,8), %xmm3     /* u2[i] */
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    xorl    %ecx, %ecx               /* j = 0 */
    movq    %r12, %rdx
    subq    $3, %rdx                 /* n-4 */

.L_loop1_j_vec:
    cmpq    %rdx, %rcx
    jg      .L_loop1_j_tail_start

    vmovupd (%r15,%rcx,8), %ymm6     /* v1[j] */
    vmovupd (%r11,%rcx,8), %ymm7     /* v2[j] */
    vmovupd (%r13,%rcx,8), %ymm8     /* A[i,j] */

    vmulpd  %ymm4, %ymm6, %ymm9      /* u1[i]*v1[j] */
    vmulpd  %ymm5, %ymm7, %ymm10     /* u2[i]*v2[j] */
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm8, %ymm9, %ymm8
    vmovupd %ymm8, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .L_loop1_j_vec

.L_loop1_j_tail_start:
.L_loop1_j_tail:
    cmpq    %r12, %rcx
    jge     .L_loop1_j_end

    movsd   (%r15,%rcx,8), %xmm6
    movsd   (%r11,%rcx,8), %xmm7
    movsd   (%r13,%rcx,8), %xmm8
    mulsd   %xmm2, %xmm6             /* u1[i]*v1[j] */
    mulsd   %xmm3, %xmm7             /* u2[i]*v2[j] */
    addsd   %xmm6, %xmm7
    addsd   %xmm8, %xmm7
    movsd   %xmm7, (%r13,%rcx,8)

    incq    %rcx
    jmp     .L_loop1_j_tail

.L_loop1_j_end:
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r13               /* next row of A */
    incq    %rbx
    jmp     .L_loop1_i
.L_loop1_end:

    /* Second loop: x[i] += beta * sum_j A[j*n+i] * y[j] */
    movq    -72(%rbp), %r13          /* A base */
    movq    -48(%rbp), %r14          /* x */
    movq    -56(%rbp), %r15          /* y */
    xorl    %ebx, %ebx               /* j = 0 */
    movq    %r13, %r10               /* row pointer */

.L_loop2_j:
    cmpq    %r12, %rbx
    jge     .L_loop2_end

    movsd   (%r15,%rbx,8), %xmm0     /* y[j] */
    movsd   -16(%rbp), %xmm1         /* beta */
    mulsd   %xmm0, %xmm1             /* factor = beta*y[j] */
    vbroadcastsd %xmm1, %ymm0

    xorl    %ecx, %ecx               /* i = 0 */
    movq    %r12, %rdx
    subq    $3, %rdx

.L_loop2_i_vec:
    cmpq    %rdx, %rcx
    jg      .L_loop2_i_tail_start

    vmovupd (%r14,%rcx,8), %ymm2     /* x[i] */
    vmovupd (%r10,%rcx,8), %ymm3     /* A[j*n+i] */
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rcx,8)

    addq    $4, %rcx
    jmp     .L_loop2_i_vec

.L_loop2_i_tail_start:
.L_loop2_i_tail:
    cmpq    %r12, %rcx
    jge     .L_loop2_i_end

    movsd   (%r14,%rcx,8), %xmm2
    movsd   (%r10,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3             /* factor * A[j*n+i] */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14,%rcx,8)

    incq    %rcx
    jmp     .L_loop2_i_tail

.L_loop2_i_end:
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    incq    %rbx
    jmp     .L_loop2_j
.L_loop2_end:

    /* Third loop: x[i] += z[i] */
    movq    -48(%rbp), %r14          /* x */
    movq    -64(%rbp), %r15          /* z */
    xorl    %ebx, %ebx
.L_loop3:
    cmpq    %r12, %rbx
    jge     .L_loop3_end
    movsd   (%r14,%rbx,8), %xmm0
    movsd   (%r15,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rbx,8)
    incq    %rbx
    jmp     .L_loop3
.L_loop3_end:

    /* Fourth loop: w[i] += alpha * sum_j A[i*n+j] * x[j] */
    movq    -40(%rbp), %r14          /* w */
    movq    -48(%rbp), %r15          /* x */
    movq    -72(%rbp), %r13          /* A base */
    xorl    %ebx, %ebx               /* i = 0 */

.L_loop4_i:
    cmpq    %r12, %rbx
    jge     .L_loop4_end

    /* Compute A_row = A + i*n*8 */
    movq    %r12, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r10               /* A_row */

    vxorpd  %ymm0, %ymm0, %ymm0      /* vector accumulator */
    vxorpd  %xmm7, %xmm7, %xmm7      /* scalar accumulator */
    xorl    %ecx, %ecx               /* j = 0 */
    movq    %r12, %rdx
    subq    $3, %rdx

.L_loop4_j_vec:
    cmpq    %rdx, %rcx
    jg      .L_loop4_j_tail_start

    vmovupd (%r10,%rcx,8), %ymm1     /* A[i*n+j] */
    vmovupd (%r15,%rcx,8), %ymm2     /* x[j] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .L_loop4_j_vec

.L_loop4_j_tail_start:
.L_loop4_j_tail:
    cmpq    %r12, %rcx
    jge     .L_loop4_j_end

    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm7
    incq    %rcx
    jmp     .L_loop4_j_tail

.L_loop4_j_end:
    /* Reduce vector accumulator */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovsd  %xmm0, %xmm5             /* sum from vector part */

    addsd   %xmm7, %xmm5             /* total sum */

    movsd   -8(%rbp), %xmm6          /* alpha */
    mulsd   %xmm5, %xmm6             /* alpha * sum */
    movsd   (%r14,%rbx,8), %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm1, (%r14,%rbx,8)

    incq    %rbx
    jmp     .L_loop4_i
.L_loop4_end:

    /* Restore registers */
    vzeroupper
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
