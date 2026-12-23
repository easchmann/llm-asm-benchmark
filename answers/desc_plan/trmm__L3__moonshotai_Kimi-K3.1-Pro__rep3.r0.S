    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve arguments and precompute row strides. */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    leaq    (,%rdi,8), %rbx         /* rbx = sizeof(double) * m */
    leaq    (,%rsi,8), %rbp         /* rbp = sizeof(double) * n */
    movq    %rdx, %r14              /* r14 = &A[i,i], initially i = 0 */
    movq    %rcx, %r15              /* r15 = B row i, initially row 0 */

    /* Replicate alpha into all four lanes of ymm15. */
    vmovddup %xmm0, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15

    xorl    %edi, %edi              /* i = 0 */

.Louter_row:
    /* Number of source rows: m - i - 1. */
    movq    %r12, %rcx
    subq    %rdi, %rcx
    decq    %rcx
    jz      .Lscale_row

    /* Initial coefficient is A[i+1,i], source is B row i+1. */
    leaq    (%r14,%rbx), %rdx
    leaq    (%r15,%rbp), %r8

.Lsource_row:
    vbroadcastsd (%rdx), %ymm14

    movq    %r15, %r9               /* Destination: B[i,*] */
    movq    %r8, %r10               /* Source: B[k,*] */
    movq    %r13, %r11              /* Columns remaining */

.Laccumulate_four:
    cmpq    $4, %r11
    jb      .Laccumulate_tail

    vmovupd (%r9), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %r11
    jmp     .Laccumulate_four

.Laccumulate_tail:
    cmpq    $2, %r11
    jb      .Laccumulate_scalar

    vmovupd (%r9), %xmm0
    vmovupd (%r10), %xmm1
    vmulpd  %xmm14, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r9)

    addq    $16, %r9
    addq    $16, %r10
    subq    $2, %r11

.Laccumulate_scalar:
    testq   %r11, %r11
    jz      .Laccumulate_done

    vmovsd  (%r9), %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

.Laccumulate_done:
    addq    %rbx, %rdx              /* Next A[k,i] */
    addq    %rbp, %r8               /* Next B[k,*] */
    decq    %rcx
    jnz     .Lsource_row

.Lscale_row:
    movq    %r15, %r9
    movq    %r13, %r11

.Lscale_four:
    cmpq    $4, %r11
    jb      .Lscale_tail

    vmovupd (%r9), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r9
    subq    $4, %r11
    jmp     .Lscale_four

.Lscale_tail:
    cmpq    $2, %r11
    jb      .Lscale_scalar

    vmovupd (%r9), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovupd %xmm0, (%r9)

    addq    $16, %r9
    subq    $2, %r11

.Lscale_scalar:
    testq   %r11, %r11
    jz      .Lrow_done

    vmovsd  (%r9), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

.Lrow_done:
    addq    %rbp, %r15              /* Next output row of B */
    leaq    8(%r14,%rbx), %r14      /* Next diagonal position of A */
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Louter_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
