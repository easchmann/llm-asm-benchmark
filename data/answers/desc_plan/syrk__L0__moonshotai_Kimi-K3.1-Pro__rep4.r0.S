    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* m */
    movq    %rcx, %r15              /* original A base */
    movq    %rcx, %r8               /* Ai = &A[0,0] */
    movq    %rdx, %r9               /* Ci = &C[0,0] */
    leaq    0(,%rsi,8), %r10        /* aStride = 8*m */
    leaq    0(,%rdi,8), %r11        /* cStride = 8*n */

    vmovapd %xmm0, %xmm14           /* alpha */
    vbroadcastsd %xmm1, %ymm15      /* beta in all four lanes */

    xorl    %ebx, %ebx              /* i = 0 */

.Lrow_loop:
    leaq    1(%rbx), %rcx
    andq    $-4, %rcx               /* V = (i+1) rounded down to 4 */
    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r15, %r14              /* ABlock = &A[0,0] */

.Lvector_test:
    cmpq    %rcx, %rbp
    jge     .Ltail_test

    vmovupd (%r9,%rbp,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    /* beta * C[i,j..j+3] */

    leaq    (%r14,%r10), %rsi       /* P1 = &A[j+1,0] */
    leaq    (%rsi,%r10), %rdi       /* P2 = &A[j+2,0] */
    leaq    (%rdi,%r10), %rdx       /* P3 = &A[j+3,0] */
                                        /* r14 = P0 = &A[j,0] */

    xorl    %eax, %eax              /* k = 0 */
.Lvector_k_loop:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4    /* alpha * A[i,k] */
    vbroadcastsd %xmm4, %ymm4

    vmovsd  (%r14,%rax,8), %xmm1
    vmovhpd (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  (%rdi,%rax,8), %xmm2
    vmovhpd (%rdx,%rax,8), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1

    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    incq    %rax
    cmpq    %r13, %rax
    jl      .Lvector_k_loop

    vmovupd %ymm0, (%r9,%rbp,8)

    addq    $4, %rbp
    leaq    (%r14,%r10,4), %r14     /* advance ABlock by four A rows */
    jmp     .Lvector_test

.Ltail_test:
    cmpq    %rbx, %rbp
    jg      .Lrow_done              /* finished when j > i */

    vmovsd  (%r9,%rbp,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    /* beta * C[i,j] */

    xorl    %eax, %eax              /* k = 0 */
.Lscalar_k_loop:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4    /* alpha * A[i,k] */
    vmovsd  (%r14,%rax,8), %xmm1    /* A[j,k] */
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    incq    %rax
    cmpq    %r13, %rax
    jl      .Lscalar_k_loop

    vmovsd  %xmm0, (%r9,%rbp,8)

    incq    %rbp
    addq    %r10, %r14              /* ABlock = next A row */
    jmp     .Ltail_test

.Lrow_done:
    addq    %r10, %r8               /* next row of A */
    addq    %r11, %r9               /* next row of C */
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
