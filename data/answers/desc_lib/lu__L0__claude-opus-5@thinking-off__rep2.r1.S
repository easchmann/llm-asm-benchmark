    .text
    .globl  lu
    .type   lu, @function

/* long lu(long n, double *A, long *ipiv)
   n in rdi, A in rsi, ipiv in rdx */
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8               /* n    */
    movq    %rsi, %r9               /* A    */
    movq    %rdx, %r10              /* ipiv */
    xorl    %eax, %eax              /* info = 0 */
    testq   %r8, %r8
    jle     .Ldone

    leaq    (,%r8,8), %r11          /* row stride in bytes = n*8 */

    movq    $0x7fffffffffffffff, %rcx
    movq    %rcx, %xmm7             /* abs mask */

    xorq    %rbx, %rbx              /* k = 0 */
    movq    %r9, %r12               /* r12 = &A[k*n + k] */

.Lkloop:
    /* ---- partial pivot search ---- */
    movq    %rbx, %rbp              /* p = k */
    movq    %r12, %r13              /* r13 = &A[p*n + k] */
    movsd   (%r12), %xmm0
    andpd   %xmm7, %xmm0            /* best = |A[k*n+k]| */

    leaq    1(%rbx), %rcx           /* i = k+1 */
    cmpq    %r8, %rcx
    jge     .Lpivdone
    leaq    (%r12,%r11), %rsi       /* &A[i*n + k] */
.Lpivloop:
    movsd   (%rsi), %xmm1
    andpd   %xmm7, %xmm1
    comisd  %xmm0, %xmm1            /* > best ? (unordered -> no) */
    jbe     .Lpivnext
    movapd  %xmm1, %xmm0
    movq    %rcx, %rbp
    movq    %rsi, %r13
.Lpivnext:
    addq    %r11, %rsi
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lpivloop
.Lpivdone:
    movq    %rbp, (%r10,%rbx,8)     /* ipiv[k] = p */

    /* ---- test pivot against zero ---- */
    movsd   (%r13), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lnonzero               /* NaN is nonzero */
    je      .Lzeropiv

.Lnonzero:
    /* ---- swap rows k and p if needed ---- */
    cmpq    %rbx, %rbp
    je      .Lnoswap
    leaq    (,%rbx,8), %rcx
    movq    %r12, %r14
    subq    %rcx, %r14              /* &A[k*n] */
    movq    %r13, %r15
    subq    %rcx, %r15              /* &A[p*n] */
    xorq    %rcx, %rcx              /* j = 0 */
.Lswaploop:
    movsd   (%r14,%rcx,8), %xmm0
    movsd   (%r15,%rcx,8), %xmm1
    movsd   %xmm1, (%r14,%rcx,8)
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lswaploop
.Lnoswap:

    /* ---- scale column below the diagonal ---- */
    leaq    1(%rbx), %rcx
    cmpq    %r8, %rcx
    jge     .Lupdate
    movsd   (%r12), %xmm4           /* pivot after swap */
    leaq    (%r12,%r11), %rsi
.Lscaleloop:
    movsd   (%rsi), %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rsi)
    addq    %r11, %rsi
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lscaleloop
    jmp     .Lupdate

.Lzeropiv:
    testq   %rax, %rax
    jnz     .Lupdate
    leaq    1(%rbx), %rax           /* info = k+1 */

.Lupdate:
    /* ---- rank-1 update of trailing submatrix ---- */
    leaq    1(%rbx), %rcx           /* i = k+1 */
    cmpq    %r8, %rcx
    jge     .Lknext

    leaq    8(%r12), %r14           /* &A[k*n + k+1] */
    movq    %r8, %r15
    subq    %rbx, %r15
    decq    %r15                    /* m = n-k-1 columns */
    leaq    (%r12,%r11), %rsi       /* &A[i*n + k] */

.Lrowloop:
    vbroadcastsd (%rsi), %ymm1      /* l = A[i*n+k] */
    leaq    8(%rsi), %rdi           /* &A[i*n + k+1] */
    movq    %r14, %rbp              /* &A[k*n + k+1] */
    movq    %r15, %r13              /* columns remaining */

    cmpq    $4, %r13
    jl      .Lcoltail
.Lcol4:
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdi), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rbp
    addq    $32, %rdi
    subq    $4, %r13
    cmpq    $4, %r13
    jge     .Lcol4

.Lcoltail:
    testq   %r13, %r13
    jle     .Lrownext
.Lcol1:
    vmovsd  (%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rbp
    addq    $8, %rdi
    decq    %r13
    jnz     .Lcol1

.Lrownext:
    addq    %r11, %rsi
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lrowloop

.Lknext:
    incq    %rbx
    addq    %r11, %r12
    addq    $8, %r12                /* &A[k*n+k] -> &A[(k+1)*n + k+1] */
    cmpq    %r8, %rbx
    jl      .Lkloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
