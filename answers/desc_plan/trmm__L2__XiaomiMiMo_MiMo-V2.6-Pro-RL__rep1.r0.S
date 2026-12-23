/* ------------------------------------------------------------------------
 * trmm:  B := alpha * A^T * B
 *
 *   m, n      : long
 *   alpha     : double
 *   A         : m x m, row-major, unit *lower* triangular
 *               (diagonal = 1 is implicit, only A[k][i], k > i, is used)
 *   B         : m x n, row-major, overwritten with alpha * A^T * B
 *
 * In-place algorithm (i = 0 .. m-1):
 *
 *      B[i][j] += A[k][i] * B[k][j]      for k = i+1 .. m-1
 *      B[i][j]  = alpha * B[i][j]
 *
 * Rows k > i are still unmodified when row i is written, so no temporary
 * buffer is needed and the natural TRMM loop order is safe in place.
 *
 * No function is called; nothing but volatile registers and 5 callee-saved
 * registers (pushed/popped) is touched.  `vzeroupper` is executed before
 * returning so the caller never suffers an AVX<->SSE transition penalty.
 *
 * Register map (after the prologue / setup):
 *   %rbx = 8*n          (row stride of B, bytes)
 *   %r12 = 8*m          (row stride of A, bytes)
 *   %r13 = q = n / 4    (number of 4-column vector steps per row)
 *   %r14 = nt = n % 4   (number of trailing scalar columns)
 *   %r15 = Bp = &B[i][0]
 *   %r10 = colBase = &A[i+1][i]
 *   %rdi = m - i        (outer iterations remaining)
 *   %r11 = kLeft = m-1-i (number of rows below row i)
 *   %r8  = &A[k][i]     (fill loop)
 *   %r9  = &B[k][0]     (fill loop)
 *   %rax,%rdx,%rcx      scratch of the per-row kernels
 *   %ymm15 = broadcast(alpha), %ymm0 = broadcast(A[k][i])
 * ------------------------------------------------------------------------
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B */

        movq    %rsi, %rbx
        shlq    $3, %rbx                /* %rbx = 8*n  (row stride of B)   */
        movq    %rdi, %r12
        shlq    $3, %r12                /* %r12 = 8*m  (row stride of A)   */
        movq    %rsi, %r13
        shrq    $2, %r13                /* %r13 = q  = n / 4               */
        movq    %rsi, %r14
        andq    $3, %r14                /* %r14 = nt = n % 4               */

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = [alpha x 4]             */

        movq    %rcx, %r15              /* %r15 = Bp = &B[0][0]            */
        leaq    (%rdx,%r12), %r10       /* %r10 = &A[1][0] = &A[i+1][i]    */
        /* %rdi = m = outer iteration count                                 */

/* =============================== OUTER LOOP =============================== */
.Louter:
        leaq    -1(%rdi), %r11          /* kLeft = m-1-i                   */
        testq   %r11, %r11
        jz      .Lscale                 /* i = m-1 : no rows below         */

        movq    %r10, %r8               /* aPtr = &A[i+1][i]               */
        leaq    (%r15,%rbx), %r9        /* Bk   = &B[i+1][0]               */

/* ---------------------------- k LOOP ------------------------------------- */
.Lkloop:
        vbroadcastsd (%r8), %ymm0       /* c = A[k][i] broadcast           */

        /* AXPY_ROW:  Bp[j] += c * Bk[j],  j = 0 .. n-1  */
        movq    %r15, %rax
        movq    %r9,  %rdx
        movq    %r13, %rcx
        testq   %rcx, %rcx
        jz      .Laxpy_tail

        .p2align 5
.Laxpy_vec:                             /* 4 columns per step              */
        vmovupd (%rax), %ymm1           /* Bp[j .. j+3]                    */
        vmovupd (%rdx), %ymm2           /* Bk[j .. j+3]                    */
        vmulpd  %ymm2, %ymm0, %ymm2     /* c * Bk                          */
        vaddpd  %ymm1, %ymm2, %ymm1     /* Bp + c*Bk                       */
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %rcx
        jnz     .Laxpy_vec

.Laxpy_tail:                            /* nt columns, exact width         */
        testq   %r14, %r14
        jz      .Lknext                 /* nt == 0                         */
        cmpq    $1, %r14
        je      .Laxpy_scalar1
        /* nt >= 2 : one packed-2 step */
        vmovupd (%rax), %xmm1
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm2, %xmm0, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm1
        vmovupd %xmm1, (%rax)
        cmpq    $3, %r14
        jne     .Lknext                 /* nt == 2 done                    */
        /* nt == 3 : one more scalar column */
        vmovsd  16(%rdx), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vmovsd  16(%rax), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, 16(%rax)
        jmp     .Lknext

.Laxpy_scalar1:                         /* nt == 1                         */
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)

.Lknext:
        addq    %r12, %r8               /* aPtr += 8*m                     */
        addq    %rbx, %r9               /* Bk   += 8*n                     */
        decq    %r11
        jnz     .Lkloop

/* ------------------------ SCALE ROW i BY alpha --------------------------- */
.Lscale:
        movq    %r15, %rax
        movq    %r13, %rcx
        testq   %rcx, %rcx
        jz      .Lscale_tail

        .p2align 5
.Lscale_vec:                            /* 4 columns per step              */
        vmovupd (%rax), %ymm1
        vmulpd  %ymm1, %ymm15, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Lscale_vec

.Lscale_tail:
        testq   %r14, %r14
        jz      .Louter_next
        cmpq    $1, %r14
        je      .Lscale_scalar1
        vmovupd (%rax), %xmm1
        vmulpd  %xmm1, %xmm15, %xmm1
        vmovupd %xmm1, (%rax)
        cmpq    $3, %r14
        jne     .Louter_next
        vmovsd  16(%rax), %xmm1
        vmulsd  %xmm1, %xmm15, %xmm1
        vmovsd  %xmm1, 16(%rax)
        jmp     .Louter_next

.Lscale_scalar1:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm1, %xmm15, %xmm1
        vmovsd  %xmm1, (%rax)

/* ------------------------------------------------------------------------ */
.Louter_next:
        addq    %rbx, %r15              /* Bp      += 8*n                  */
        addq    %r12, %r10              /* colBase += 8*m + 8              */
        addq    $8, %r10                /*   (&A[i+1][i] -> &A[i+2][i+1])  */
        decq    %rdi                    /* one outer iteration done        */
        jnz     .Louter

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
