/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Performs tsteps steps of the 5-point Jacobi stencil:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for interior points 1 <= i,j <= n-2. Border elements are never written.
 *
 * n >= 3, tsteps >= 1.
 */
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r14
    push    %r15

    /* r14 = rowbytes = n*8                                       */
    mov     %rsi, %r14
    shl     $3, %r14
    /* r12 = last interior column offset = 8*(n-2) = 8n-16        */
    lea     -16(%r14), %r12
    /* rbp = vector limit = last legal vector start = 8n-40        */
    lea     -40(%r14), %rbp
    /* r15 = number of interior rows = n-2                        */
    mov     %rsi, %r15
    sub     $2, %r15

    /* ymm5/xmm5 = 0.2 in every lane                              */
    vmovsd  .LC0(%rip), %xmm5
    vbroadcastsd %xmm5, %ymm5

.Ltstep:
    /* ------------------------------------------------------------
     * Kernel 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]
     *                            +A[i+1][j]+A[i-1][j])
     * ------------------------------------------------------------ */
    mov     %rdx, %r8               /* r8  = &A[i-1][0], i = 1 */
    lea     (%rdx,%r14), %r9        /* r9  = &A[i][0]          */
    lea     (%rdx,%r14,2), %r10     /* r10 = &A[i+1][0]        */
    lea     (%rcx,%r14), %r11       /* r11 = &B[i][0]          */
    mov     %r15, %rbx
.Lk1row:
    mov     $8, %rax                /* rax = byte offset of column j=1 */

    /* vectorized loop over interior columns, 4 doubles at a time */
    cmp     %rbp, %rax
    jg      .Lk1s
.Lk1vec:
    vmovupd (%r9,%rax), %ymm1       /* A[i][j .. j+3]      */
    vmovupd -8(%r9,%rax), %ymm0     /* A[i][j-1 .. j+2]    */
    vmovupd 8(%r9,%rax), %ymm2      /* A[i][j+1 .. j+4]    */
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r10,%rax), %ymm1, %ymm1   /* A[i+1][j..] */
    vaddpd  (%r8,%rax), %ymm1, %ymm1    /* A[i-1][j..] */
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax)
    add     $32, %rax
    cmp     %rbp, %rax
    jle     .Lk1vec
.Lk1s:
    /* scalar loop for remaining interior columns (tail handling) */
    cmp     %r12, %rax
    jg      .Lk1endrow
.Lk1sc:
    vmovsd  (%r9,%rax), %xmm0
    vaddsd  -8(%r9,%rax), %xmm0, %xmm0
    vaddsd  8(%r9,%rax), %xmm0, %xmm0
    vaddsd  (%r10,%rax), %xmm0, %xmm0
    vaddsd  (%r8,%rax), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
    add     $8, %rax
    cmp     %r12, %rax
    jle     .Lk1sc
.Lk1endrow:
    add     %r14, %r8
    add     %r14, %r9
    add     %r14, %r10
    add     %r14, %r11
    dec     %rbx
    jnz     .Lk1row

    /* ------------------------------------------------------------
     * Kernel 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]
     *                            +B[i+1][j]+B[i-1][j])
     * ------------------------------------------------------------ */
    mov     %rcx, %r8               /* r8  = &B[i-1][0], i = 1 */
    lea     (%rcx,%r14), %r9        /* r9  = &B[i][0]          */
    lea     (%rcx,%r14,2), %r10     /* r10 = &B[i+1][0]        */
    lea     (%rdx,%r14), %r11       /* r11 = &A[i][0]          */
    mov     %r15, %rbx
.Lk2row:
    mov     $8, %rax

    cmp     %rbp, %rax
    jg      .Lk2s
.Lk2vec:
    vmovupd (%r9,%rax), %ymm1
    vmovupd -8(%r9,%rax), %ymm0
    vmovupd 8(%r9,%rax), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r10,%rax), %ymm1, %ymm1
    vaddpd  (%r8,%rax), %ymm1, %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax)
    add     $32, %rax
    cmp     %rbp, %rax
    jle     .Lk2vec
.Lk2s:
    cmp     %r12, %rax
    jg      .Lk2endrow
.Lk2sc:
    vmovsd  (%r9,%rax), %xmm0
    vaddsd  -8(%r9,%rax), %xmm0, %xmm0
    vaddsd  8(%r9,%rax), %xmm0, %xmm0
    vaddsd  (%r10,%rax), %xmm0, %xmm0
    vaddsd  (%r8,%rax), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
    add     $8, %rax
    cmp     %r12, %rax
    jle     .Lk2sc
.Lk2endrow:
    add     %r14, %r8
    add     %r14, %r9
    add     %r14, %r10
    add     %r14, %r11
    dec     %rbx
    jnz     .Lk2row

    dec     %rdi
    jnz     .Ltstep

    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d
