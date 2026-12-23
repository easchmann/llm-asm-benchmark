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

    /* Persistent values. */
    movq    %rdi, %rbx                  /* n */
    movq    %rsi, %r12                  /* A */
    leaq    0(,%rdi,8), %r10            /* rowBytes = 8*n */
    movq    %rdi, %r11
    andq    $-4, %r11                   /* nVec = n & -4 */
    vbroadcastsd %xmm0, %ymm14          /* alpha */
    vbroadcastsd %xmm1, %ymm15          /* beta */

    /*
     * Stage 1:
     * A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
     */
    movq    %rdx, %r13                  /* u1 */
    movq    %rcx, %r14                  /* v1 */
    movq    %r8, %r15                   /* u2 */
                                            /* r9 = v2 */
    movq    %r12, %rsi                  /* current A row */
    xorl    %eax, %eax                  /* i = 0 */

.Lstage1_row:
    cmpq    %rbx, %rax
    jge     .Lstage1_done

    vbroadcastsd (%r13,%rax,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r15,%rax,8), %ymm1   /* u2[i] */
    xorl    %ecx, %ecx                  /* j = 0 */

.Lstage1_vector:
    cmpq    %r11, %rcx
    jge     .Lstage1_tail

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%r14,%rcx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd (%r9,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lstage1_vector

.Lstage1_tail:
    cmpq    %rbx, %rcx
    jge     .Lstage1_row_done

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  (%r14,%rcx,8), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lstage1_tail

.Lstage1_row_done:
    addq    %r10, %rsi
    incq    %rax
    jmp     .Lstage1_row

.Lstage1_done:
    /*
     * Stage 2, with the loops interchanged:
     * for each j, add beta*A[j,i]*y[j] to x[i].
     * Each individual x[i] still receives contributions in increasing j order.
     */
    movq    24(%rbp), %r13              /* x */
    movq    32(%rbp), %r15              /* y */
    movq    %r12, %rsi                  /* current A row */
    xorl    %eax, %eax                  /* j = 0 */

.Lstage2_row:
    cmpq    %rbx, %rax
    jge     .Lstage2_done

    vbroadcastsd (%r15,%rax,8), %ymm0   /* y[j] */
    xorl    %ecx, %ecx                  /* i = 0 */

.Lstage2_vector:
    cmpq    %r11, %rcx
    jge     .Lstage2_tail

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1        /* beta * A[j,i] */
    vmulpd  %ymm0, %ymm1, %ymm1         /* ... * y[j] */

    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .Lstage2_vector

.Lstage2_tail:
    cmpq    %rbx, %rcx
    jge     .Lstage2_row_done

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)

    incq    %rcx
    jmp     .Lstage2_tail

.Lstage2_row_done:
    addq    %r10, %rsi
    incq    %rax
    jmp     .Lstage2_row

.Lstage2_done:
    /* Stage 3: x[i] += z[i]. */
    movq    40(%rbp), %rdx              /* z */
    xorl    %ecx, %ecx                  /* i = 0 */

.Lstage3_vector:
    cmpq    %r11, %rcx
    jge     .Lstage3_tail

    vmovupd (%r13,%rcx,8), %ymm0
    vaddpd  (%rdx,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .Lstage3_vector

.Lstage3_tail:
    cmpq    %rbx, %rcx
    jge     .Lstage3_done

    vmovsd  (%r13,%rcx,8), %xmm0
    vaddsd  (%rdx,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)

    incq    %rcx
    jmp     .Lstage3_tail

.Lstage3_done:
    /*
     * Stage 4:
     * w[i] += alpha*A[i,j]*x[j], with scalar j-ordered accumulation.
     */
    movq    16(%rbp), %r14              /* w */
    movq    %r12, %rsi                  /* current A row */
    xorl    %eax, %eax                  /* i = 0 */

.Lstage4_row:
    cmpq    %rbx, %rax
    jge     .Lstage4_done

    vmovsd  (%r14,%rax,8), %xmm0        /* running w[i] */
    xorl    %ecx, %ecx                  /* j = 0 */

.Lstage4_inner:
    cmpq    %rbx, %rcx
    jge     .Lstage4_row_done

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1        /* alpha * A[i,j] */
    vmulsd  (%r13,%rcx,8), %xmm1, %xmm1 /* ... * x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lstage4_inner

.Lstage4_row_done:
    vmovsd  %xmm0, (%r14,%rax,8)
    addq    %r10, %rsi
    incq    %rax
    jmp     .Lstage4_row

.Lstage4_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
