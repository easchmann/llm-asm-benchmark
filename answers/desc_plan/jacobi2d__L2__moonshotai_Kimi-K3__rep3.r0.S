/* jacobi2d - 5-point Jacobi stencil (A <-> B), x86-64 SysV, GNU as, AT&T syntax */
/* void jacobi2d(long tsteps /* rdi, long n /* rsi, double *A /* rdx, double *B /* rcx) */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12                  /* r12 = base of A                  */
    movq    %rcx, %r13                  /* r13 = base of B                  */
    leaq    0(,%rsi,8), %r14            /* r14 = 8*n   (row stride, bytes)  */
    leaq    -2(%rsi), %r9               /* r9  = n-2   (interior extent)    */
    leaq    -16(,%rsi,8), %r15          /* r15 = 8*(n-2) (interior bytes)   */
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    leaq    0(,%rax,8), %rbx            /* rbx = 8*((n-2)&-4) (vector bytes)*/
    vbroadcastsd .LC0(%rip), %ymm7      /* ymm7 = 0.2 in all four lanes     */

    testq   %rdi, %rdi                  /* guard: tsteps >= 1 per contract  */
    je      .Ldone

.Ltstep:
    /* ---------------- Pass 1: read A (r12), write B (r13) ---------------- */
    leaq    8(%r12), %rcx               /* rcx = &A[0][1]  (row above)      */
    leaq    (%rcx,%r14), %rdx           /* rdx = &A[1][1]  (current row)    */
    leaq    (%rdx,%r14), %rsi           /* rsi = &A[2][1]  (row below)      */
    leaq    8(%r13,%r14), %r8           /* r8  = &B[1][1]  (destination)    */
    movq    %r9, %r10                   /* row counter = n-2                */

.Lp1row:
    xorl    %eax, %eax                  /* k = 8*(j-1), start of row        */
    testq   %rbx, %rbx
    je      .Lp1tail
.Lp1vec:                                /* 4 doubles per iteration          */
    vmovupd (%rcx,%rax), %ymm0          /* up    = A[i-1][j]                */
    vmovupd (%rdx,%rax), %ymm1          /* cent  = A[i][j]                  */
    vmovupd -8(%rdx,%rax), %ymm2        /* left  = A[i][j-1]                */
    vmovupd 8(%rdx,%rax), %ymm3         /* right = A[i][j+1]                */
    vmovupd (%rsi,%rax), %ymm4          /* down  = A[i+1][j]                */
    vaddpd  %ymm2, %ymm1, %ymm1         /* cent + left                      */
    vaddpd  %ymm3, %ymm1, %ymm1         /*      + right                     */
    vaddpd  %ymm4, %ymm1, %ymm1         /*      + down                      */
    vaddpd  %ymm0, %ymm1, %ymm1         /*      + up   (C order preserved)  */
    vmulpd  %ymm7, %ymm1, %ymm1         /*      * 0.2                       */
    vmovupd %ymm1, (%r8,%rax)           /* B[i][j] = ...                    */
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Lp1vec
.Lp1tail:
    cmpq    %r15, %rax
    jae     .Lp1next
.Lp1tailloop:                           /* scalar remainder, 1 double       */
    vmovsd  (%rcx,%rax), %xmm0
    vmovsd  (%rdx,%rax), %xmm1
    vmovsd  -8(%rdx,%rax), %xmm2
    vmovsd  8(%rdx,%rax), %xmm3
    vmovsd  (%rsi,%rax), %xmm4
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax)
    addq    $8, %rax
    cmpq    %r15, %rax
    jb      .Lp1tailloop
.Lp1next:
    addq    %r14, %rcx                  /* advance all four pointers one row*/
    addq    %r14, %rdx
    addq    %r14, %rsi
    addq    %r14, %r8
    decq    %r10
    jne     .Lp1row

    /* ---------------- Pass 2: read B (r13), write A (r12) ---------------- */
    leaq    8(%r13), %rcx               /* rcx = &B[0][1]                   */
    leaq    (%rcx,%r14), %rdx           /* rdx = &B[1][1]                   */
    leaq    (%rdx,%r14), %rsi           /* rsi = &B[2][1]                   */
    leaq    8(%r12,%r14), %r8           /* r8  = &A[1][1]                   */
    movq    %r9, %r10                   /* row counter = n-2                */

.Lp2row:
    xorl    %eax, %eax
    testq   %rbx, %rbx
    je      .Lp2tail
.Lp2vec:
    vmovupd (%rcx,%rax), %ymm0          /* up    = B[i-1][j]                */
    vmovupd (%rdx,%rax), %ymm1          /* cent  = B[i][j]                  */
    vmovupd -8(%rdx,%rax), %ymm2        /* left  = B[i][j-1]                */
    vmovupd 8(%rdx,%rax), %ymm3         /* right = B[i][j+1]                */
    vmovupd (%rsi,%rax), %ymm4          /* down  = B[i+1][j]                */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax)           /* A[i][j] = ...                    */
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Lp2vec
.Lp2tail:
    cmpq    %r15, %rax
    jae     .Lp2next
.Lp2tailloop:
    vmovsd  (%rcx,%rax), %xmm0
    vmovsd  (%rdx,%rax), %xmm1
    vmovsd  -8(%rdx,%rax), %xmm2
    vmovsd  8(%rdx,%rax), %xmm3
    vmovsd  (%rsi,%rax), %xmm4
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax)
    addq    $8, %rax
    cmpq    %r15, %rax
    jb      .Lp2tailloop
.Lp2next:
    addq    %r14, %rcx
    addq    %r14, %rdx
    addq    %r14, %rsi
    addq    %r14, %r8
    decq    %r10
    jne     .Lp2row

    decq    %rdi                        /* one full time step done          */
    jne     .Ltstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
