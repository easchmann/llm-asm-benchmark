/* trmv
 *
 *   void trmv(long n, const double *L, const double *x, double *y);
 *
 * y = L * x, where L is a row-major n x n lower triangular matrix;
 * element (i, j) lives at L[i*n + j] and entries with j > i are meaningless.
 *
 * System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Per row i we compute
 *     s = sum_{0 <= j <= i} L[i][j] * x[j]
 * using 4-wide AVX work for j = 0 .. floor((i+1)/4)*4 - 1 and a scalar
 * tail for the remaining columns.  Nothing above the diagonal is ever read.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        xorq    %r8, %r8                /* i = 0                             */

.Lrow_loop:
        cmpq    %rdi, %r8
        jge     .Ldone

        leaq    1(%r8), %r10            /* r10 = i+1 = # of live entries     */
        movq    %r10, %r11
        shrq    $2, %r11
        shlq    $2, %r11                /* r11 = floor((i+1)/4)*4            */

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulator lanes               */
        xorq    %r9, %r9                /* j = 0                             */

/* -------- vector part: 4 dot-product lanes --------------------------- */
.Lvec_loop:
        cmpq    %r11, %r9
        jae     .Lreduce
        vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j..j+3]                      */
        vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r9
        jmp     .Lvec_loop

/* -------- horizontal reduction of the 4 lanes ------------------------ */
.Lreduce:
        /* ymm0 = [a0+a1, a0+a1, a2+a3, a2+a3] -> xmm0[0] = a0+a1+a2+a3    */
        vhaddpd %ymm0, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

/* -------- scalar tail: j = floor((i+1)/4)*4 .. i --------------------- */
        movq    %r11, %r9
.Lscal_loop:
        cmpq    %r10, %r9
        jge     .Lstore
        vmovsd  (%rsi,%r9,8), %xmm1     /* L[i][j], j <= i: never past diag. */
        vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r9
        jmp     .Lscal_loop

/* -------- store y[i] and advance the row pointer --------------------- */
.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)

        leaq    (%rsi,%rdi,8), %rsi     /* row i+1 starts 8*n bytes later    */
        incq    %r8
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
