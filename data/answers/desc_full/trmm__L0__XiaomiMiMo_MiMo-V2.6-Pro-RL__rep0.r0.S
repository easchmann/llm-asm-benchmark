/*
 *  void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *  A : m x m, row-major, unit lower triangular.
 *      Only A[k*m + i] with k > i (below the diagonal) is used; the
 *      diagonal is implicitly 1, everything above is ignored.
 *  B : m x n, row-major, input and output.
 *
 *  Computed (row-wise):
 *      B row i = alpha * ( B row i + sum_{k=i+1}^{m-1} A[k*m+i] * (B row k) )
 *
 *  The multiply and the add are done as separate instructions (no FMA) and
 *  k runs upward, so each element sees exactly the same sequence of
 *  floating point operations as the reference triple loop.
 *
 *  System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 *  Registers used (all caller-saved, nothing is called):
 *      r8  = strideA = 8*m     (step of column i of A while descending rows)
 *      r9  = strideB = 8*n     (length in bytes of one row of B)
 *      r10 = endB   = B + 8*m*n
 *      rdi = walk pointer into column i of A (A + 8*i + (i+1)*strideA)
 *      r11 = walk pointer of A inside the k-loop
 *      rdx = row i of B ("bi")
 *      rsi = row k of B ("bk")
 *      rax/rcx = temporaries
 *      ymm0 = alpha broadcast, ymm1 = A[k*m+i] broadcast
 */
        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        subq    $8, %rsp                    /* scratch slot; rsp stays aligned */
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm0          /* ymm0 = [alpha, alpha, alpha, alpha] */

        leaq    (,%rdi,8), %r8              /* r8 = 8*m   (stride of A) */
        leaq    (,%rsi,8), %r9              /* r9 = 8*n   (bytes per row of B) */

        movq    %rdi, %r10
        imulq   %rsi, %r10                  /* r10 = m*n */
        leaq    (%rcx,%r10,8), %r10         /* r10 = endB = B + 8*m*n */

        leaq    (%rdx,%r8), %rdi            /* rAstart = A + 8*i + (i+1)*8*m, i = 0 */
        movq    %rcx, %rdx                  /* rdx = row i of B */

        .p2align 4
.Li:
        cmpq    %r10, %rdx
        jae     .Ldone                      /* all rows of B processed */

        movq    %rdi, %r11                  /* r11 = pointer into column i of A */
        leaq    (%rdx,%r9), %rsi            /* rsi = row k of B, k = i+1 */

        .p2align 4
.Lk:
        cmpq    %r10, %rsi
        jae     .Lkend                      /* last row of B used was row m-1 */

        vbroadcastsd (%r11), %ymm1          /* ymm1 = A[k*m + i] */
        addq    %r8, %r11                   /* step to A[(k+1)*m + i] */

        /* row i += A[k*m+i] * row k ; rdx is restored, rsi advances by r9 */
        movq    %r9, %rcx
        shrq    $5, %rcx                    /* rcx = n / 4  (32-byte chunks) */
        testq   %rcx, %rcx
        je      2f
1:      vmulpd  (%rsi), %ymm1, %ymm2
        vaddpd  (%rdx), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %rcx
        jnz     1b
2:      movq    %r9, %rcx
        andq    $24, %rcx                   /* tail bytes = (n % 4) * 8 */
        je      4f
3:      vmulsd  (%rsi), %xmm1, %xmm2
        vaddsd  (%rdx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        addq    $8, %rsi
        subq    $8, %rcx
        jnz     3b
4:      subq    %r9, %rdx                   /* restore rdx = row i of B */
        jmp     .Lk

.Lkend:
        /* row i *= alpha ; afterwards rdx points to row i+1 */
        movq    %r9, %rcx
        shrq    $5, %rcx
        testq   %rcx, %rcx
        je      6f
5:      vmulpd  (%rdx), %ymm0, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        decq    %rcx
        jnz     5b
6:      movq    %r9, %rcx
        andq    $24, %rcx
        je      8f
7:      vmulsd  (%rdx), %xmm0, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        subq    $8, %rcx
        jnz     7b
8:
        addq    %r8, %rdi
        addq    $8, %rdi                    /* rAstart = A + 8*(i+1) + (i+2)*8*m */
        jmp     .Li

.Ldone:
        addq    $8, %rsp
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
