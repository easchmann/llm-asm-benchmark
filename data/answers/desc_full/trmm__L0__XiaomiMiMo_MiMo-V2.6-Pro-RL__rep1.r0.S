/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 *   for i in 0..m-1
 *     for j in 0..n-1
 *       for k in i+1..m-1
 *          B[i*n+j] += A[k*m+i] * B[k*n+j];   // A unit lower triangular
 *       B[i*n+j] = alpha * B[i*n+j];
 *
 * Since only rows k > i of B are read while row i is written, rows are
 * consumed in increasing i order and every row k is still untouched when
 * it is used.
 *
 * Implementation: row i is processed one row of B at a time; for each i the
 * whole row is swept in vector chunks (8, 4, 2, 1 doubles).  Inside a chunk
 * the value B[i*n+j] lives in registers and accumulates a[k][i]*B[k*n+j] in
 * exactly the same k order as the scalar reference (plain multiply followed
 * by add, no FMA), so the results are bit-identical to the C code.
 *
 * No calls, AVX/AVX2 only.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        testq   %rdi, %rdi
        jz      .Ldone
        testq   %rsi, %rsi
        jz      .Ldone

        movq    %rdi, %r12         /* r12 = m (row counter)            */
        movq    %rsi, %r13         /* r13 = n                          */
        leaq    (,%r12,8), %r8     /* r8  = 8*m : A row stride         */
        leaq    (,%r13,8), %r9     /* r9  = 8*n : B row stride         */

        vbroadcastsd %xmm0, %ymm13 /* ymm13 = [alpha, alpha, alpha, alpha] */

        movq    %rcx, %rdi         /* rdi = &B[i][0]                   */
        leaq    (%rdx,%r8), %rsi   /* rsi = &A[i+1][i]  (i = 0)        */
        movq    %r12, %rbx         /* rbx = #k terms = m-1-i           */
        decq    %rbx

/* ====================================================================
 * row i :  rdi = &B[i][0],  rsi = &A[i+1][i],  rbx = m-1-i
 * ==================================================================== */
.Lrow:
        movq    %r13, %rax         /* rax = doubles left in this row   */

/* ---- 8 doubles (2 x 256 bit) ------------------------------------- */
.Lj8:
        cmpq    $8, %rax
        jb      .Lj4
        movq    %rsi, %rcx         /* rcx = &A[k][i]                   */
        movq    %rdi, %rdx
        addq    %r9, %rdx          /* rdx = &B[k][j]  (k = i+1)        */
        movq    %rbx, %r10         /* r10 = #k iterations              */
        vmovupd (%rdi), %ymm0      /* accumulators = B[i][j..]         */
        vmovupd 32(%rdi), %ymm1
        testq   %r10, %r10
        jz      .Lk8_done
.Lk8:
        vbroadcastsd (%rcx), %ymm2 /* ymm2 = A[k][i]                   */
        vmovupd (%rdx), %ymm3
        vmovupd 32(%rdx), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r8, %rcx          /* next A row  (k+1)                */
        addq    %r9, %rdx          /* next B row  (k+1)                */
        decq    %r10
        jnz     .Lk8
.Lk8_done:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rax
        jmp     .Lj8

/* ---- 4 doubles (256 bit) ----------------------------------------- */
.Lj4:
        cmpq    $4, %rax
        jb      .Lj2
        movq    %rsi, %rcx
        movq    %rdi, %rdx
        addq    %r9, %rdx
        movq    %rbx, %r10
        vmovupd (%rdi), %ymm0
        testq   %r10, %r10
        jz      .Lk4_done
.Lk4:
        vbroadcastsd (%rcx), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r8, %rcx
        addq    %r9, %rdx
        decq    %r10
        jnz     .Lk4
.Lk4_done:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax

/* ---- 2 doubles (128 bit) ----------------------------------------- */
.Lj2:
        cmpq    $2, %rax
        jb      .Lj1
        movq    %rsi, %rcx
        movq    %rdi, %rdx
        addq    %r9, %rdx
        movq    %rbx, %r10
        vmovupd (%rdi), %xmm0
        testq   %r10, %r10
        jz      .Lk2_done
.Lk2:
        vbroadcastsd (%rcx), %ymm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm2, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        addq    %r8, %rcx
        addq    %r9, %rdx
        decq    %r10
        jnz     .Lk2
.Lk2_done:
        vmulpd  %xmm13, %xmm0, %xmm0
        vmovupd %xmm0, (%rdi)
        addq    $16, %rdi
        subq    $2, %rax

/* ---- 1 double tail ----------------------------------------------- */
.Lj1:
        testq   %rax, %rax
        jz      .Lnext_row
        movq    %rsi, %rcx
        movq    %rdi, %rdx
        addq    %r9, %rdx
        movq    %rbx, %r10
        vmovsd  (%rdi), %xmm0
        testq   %r10, %r10
        jz      .Lk1_done
.Lk1:
        vbroadcastsd (%rcx), %ymm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    %r8, %rcx
        addq    %r9, %rdx
        decq    %r10
        jnz     .Lk1
.Lk1_done:
        vmulsd  %xmm13, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi

/* ---- next row ---------------------------------------------------- */
.Lnext_row:
        leaq    8(%rsi,%r8), %rsi  /* &A[i+2][i+1] = &A[i+1][i] + 8*m + 8 */
        decq    %r12               /* one row done                     */
        decq    %rbx               /* one k term less for the next row */
        testq   %r12, %r12
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
