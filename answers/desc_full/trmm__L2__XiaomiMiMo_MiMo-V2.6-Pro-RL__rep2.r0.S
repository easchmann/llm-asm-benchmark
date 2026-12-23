/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B     (A : m x m unit lower triangular, row-major
 *                             B : m x n, row-major, in-place)
 *
 *  Because A is unit lower triangular with only A[k][i] (k > i) meaningful,
 *
 *      (A^T B)[i][j] =  B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j]
 *
 *  The rows k > i are still untouched when row i is produced, so an in-place
 *  update with the row loop running downwards (i = 0 .. m-1) is valid.
 *
 *  Written in GNU AS, AT&T syntax, System V AMD64 ABI.
 *  Only AVX (and the guaranteed SSE2 subset via the scalar tail) is used,
 *  no external calls.
 */

    .text
    .p2align 4
    .globl  trmm
    .type   trmm, @function

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*  rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B  (row-major)   */

    leaq    (,%rsi,8), %r8          /* r8 = 8*n : row stride of B (bytes)   */
    leaq    (,%rdi,8), %r9          /* r9 = 8*m : row stride of A (bytes)   */
    movq    %rdi, %r14              /* r14 = m                              */
    movq    %rsi, %r15              /* r15 = n                              */

    /*  rsi = byte limit of the vectorised part: 8 * (n & ~3)               */
    movq    %r15, %rsi
    andq    $-4, %rsi
    shlq    $3, %rsi

    /*  ymm15 = alpha x 4                                                   */
    subq    $8, %rsp
    vmovsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm15
    addq    $8, %rsp

    xorq    %rbx, %rbx              /* rbx = byte offset of the 1st column   */

/* ------------------------------------------------------------------ *
 *  16 column tiles (4 accumulators) : columns 0 .. rsi-1
 * ------------------------------------------------------------------ */
.Ltile16:
    movq    %rsi, %rdi
    subq    %rbx, %rdi
    cmpq    $128, %rdi
    jl      .Ltile4

    leaq    (%rcx,%rbx), %r12       /* r12 = &B[i][col]                      */
    leaq    (%rdx,%r9), %r10        /* r10 = &A[k=1][i=0]                    */
    xorl    %r13d, %r13d            /* i = 0                                 */

.Lt16_row:
    vmovupd (%r12), %ymm0           /* acc = B[i][col .. col+15]             */
    vmovupd 32(%r12), %ymm1
    vmovupd 64(%r12), %ymm2
    vmovupd 96(%r12), %ymm3

    leaq    (%r12,%r8), %r11        /* r11 = &B[i+1][col]                    */
    movq    %r10, %rax              /* rax = &A[i+1][i]                      */
    movq    %r14, %rbp
    subq    %r13, %rbp
    decq    %rbp                    /* # of k iterations = m - i - 1         */
    jle     .Lt16_store

.Lt16_k:
    vbroadcastsd (%rax), %ymm4      /* a = A[k][i]                           */
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    %r9, %rax               /* next A[k][i]                          */
    addq    %r8, %r11               /* next row of B                         */
    decq    %rbp
    jnz     .Lt16_k

.Lt16_store:
    vmulpd  %ymm15, %ymm0, %ymm0    /* multiply by alpha                     */
    vmovupd %ymm0, (%r12)
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r12)
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r12)
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r12)

    addq    %r8, %r12               /* next row of B                         */
    addq    $8, %r10
    addq    %r9, %r10               /* &A[i+2][i+1]                          */
    incq    %r13
    cmpq    %r14, %r13
    jl      .Lt16_row

    addq    $128, %rbx
    jmp     .Ltile16

/* ------------------------------------------------------------------ *
 *  4 column tiles (1 accumulator) : remainder of 128 byte multiples
 * ------------------------------------------------------------------ */
.Ltile4:
    movq    %rsi, %rdi
    subq    %rbx, %rdi
    cmpq    $32, %rdi
    jl      .Lscalar

    leaq    (%rcx,%rbx), %r12
    leaq    (%rdx,%r9), %r10
    xorl    %r13d, %r13d

.Lt4_row:
    vmovupd (%r12), %ymm0
    leaq    (%r12,%r8), %r11
    movq    %r10, %rax
    movq    %r14, %rbp
    subq    %r13, %rbp
    decq    %rbp
    jle     .Lt4_store

.Lt4_k:
    vbroadcastsd (%rax), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r9, %rax
    addq    %r8, %r11
    decq    %rbp
    jnz     .Lt4_k

.Lt4_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)

    addq    %r8, %r12
    addq    $8, %r10
    addq    %r9, %r10
    incq    %r13
    cmpq    %r14, %r13
    jl      .Lt4_row

    addq    $32, %rbx
    jmp     .Ltile4

/* ------------------------------------------------------------------ *
 *  scalar tail : the last n & 3 columns
 * ------------------------------------------------------------------ */
.Lscalar:
    movq    %r15, %rdi
    shlq    $3, %rdi                /* rdi = 8*n                            */
    cmpq    %rdi, %rsi
    jge     .Ldone

    movq    %rsi, %rbx              /* first scalar column                  */

.Lcol:
    leaq    (%rcx,%rbx), %r12       /* &B[i][col]                           */
    leaq    (%rdx,%r9), %r10        /* &A[i+1][i]                           */
    xorl    %r13d, %r13d            /* i = 0                                */

.Ls_row:
    vmovsd  (%r12), %xmm0
    leaq    (%r12,%r8), %r11
    movq    %r10, %rax
    movq    %r14, %rbp
    subq    %r13, %rbp
    decq    %rbp
    jle     .Ls_store

.Ls_k:
    vmovsd  (%rax), %xmm1           /* a = A[k][i]                          */
    vmulsd  (%r11), %xmm1, %xmm1    /* a * B[k][col]                        */
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r9, %rax
    addq    %r8, %r11
    decq    %rbp
    jnz     .Ls_k

.Ls_store:
    vmulsd  %xmm15, %xmm0, %xmm0    /* alpha * acc                          */
    vmovsd  %xmm0, (%r12)

    addq    %r8, %r12
    addq    $8, %r10
    addq    %r9, %r10
    incq    %r13
    cmpq    %r14, %r13
    jl      .Ls_row

    addq    $8, %rbx
    cmpq    %rdi, %rbx
    jl      .Lcol

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
