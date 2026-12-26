/* call-id: 748034 */
/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  B = alpha * A^T * B ,  A unit lower triangular (m x m), B is m x n
 *
 *  Equivalent scalar code:
 *    for (i = 0; i < m; i++) {
 *      for (j = 0; j < n; j++) {
 *        for (k = i+1; k < m; k++)
 *          B[i*n+j] += A[k*m+i] * B[k*n+j];
 *        B[i*n+j] *= alpha;
 *      }
 *    }
 *
 *  Rows are produced in increasing i, and only rows k > i (not yet
 *  modified) are read, so the update can be done in place.
 *
 *  Arguments: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *  Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
 */

        .text
        .globl  trmm
        .type   trmm,@function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm15          /* alpha in all lanes        */

        leaq    0(,%rsi,8), %r9             /* r9  = n*8 (B row stride)  */
        leaq    0(,%rdi,8), %r10            /* r10 = m*8 (A row stride)  */

        movq    %rcx, %r12                  /* r12 = &B[i][0], i = 0     */
        xorq    %r11, %r11                  /* r11 = i                   */

/* ---------------------------------------------------------------- */
.Li_loop:
        /* r13 = &A[i+1][i] = A + (i+1)*m*8 + i*8 */
        movq    %r11, %rax
        incq    %rax
        imulq   %r10, %rax
        leaq    (%rdx,%rax), %r13
        leaq    (%r13,%r11,8), %r13

        /* r14 = number of k iterations = m - i - 1 */
        movq    %rdi, %r14
        subq    %r11, %r14
        decq    %r14

        /* r15 = &B[i+1][0] */
        leaq    (%r12,%r9), %r15

        xorq    %rbx, %rbx                  /* rbx = j*8 (byte offset)   */
        movq    %rsi, %r8                   /* r8  = remaining columns   */

/* ------------------- 16 columns at a time ----------------------- */
.Lj16_loop:
        cmpq    $16, %r8
        jl      .Lj4_loop

        vmovupd (%r12,%rbx), %ymm0
        vmovupd 32(%r12,%rbx), %ymm1
        vmovupd 64(%r12,%rbx), %ymm2
        vmovupd 96(%r12,%rbx), %ymm3

        movq    %r13, %rax                  /* &A[k][i]   */
        leaq    (%r15,%rbx), %rcx           /* &B[k][j]   */
        movq    %r14, %rbp                  /* k counter  */
        testq   %rbp, %rbp
        jz      .Lk16_done
.Lk16:
        vbroadcastsd (%rax), %ymm4
        vmulpd  (%rcx), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%rcx), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  64(%rcx), %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  96(%rcx), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    %r10, %rax
        addq    %r9, %rcx
        decq    %rbp
        jnz     .Lk16
.Lk16_done:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r12,%rbx)
        vmovupd %ymm1, 32(%r12,%rbx)
        vmovupd %ymm2, 64(%r12,%rbx)
        vmovupd %ymm3, 96(%r12,%rbx)

        addq    $128, %rbx
        subq    $16, %r8
        jmp     .Lj16_loop

/* -------------------- 4 columns at a time ----------------------- */
.Lj4_loop:
        cmpq    $4, %r8
        jl      .Lj1_test

        vmovupd (%r12,%rbx), %ymm0

        movq    %r13, %rax
        leaq    (%r15,%rbx), %rcx
        movq    %r14, %rbp
        testq   %rbp, %rbp
        jz      .Lk4_done
.Lk4:
        vbroadcastsd (%rax), %ymm4
        vmulpd  (%rcx), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r10, %rax
        addq    %r9, %rcx
        decq    %rbp
        jnz     .Lk4
.Lk4_done:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rbx)

        addq    $32, %rbx
        subq    $4, %r8
        jmp     .Lj4_loop

/* ------------------------ scalar tail --------------------------- */
.Lj1_test:
        testq   %r8, %r8
        jz      .Lj_done
.Lj1_loop:
        vmovsd  (%r12,%rbx), %xmm0

        movq    %r13, %rax
        leaq    (%r15,%rbx), %rcx
        movq    %r14, %rbp
        testq   %rbp, %rbp
        jz      .Lk1_done
.Lk1:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rcx), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq    %r10, %rax
        addq    %r9, %rcx
        decq    %rbp
        jnz     .Lk1
.Lk1_done:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rbx)

        addq    $8, %rbx
        decq    %r8
        jnz     .Lj1_loop

.Lj_done:
        addq    %r9, %r12                   /* next B row */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Li_loop

        vzeroupper
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
