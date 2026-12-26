/*  trmm.S  --  x86-64 (System V AMD64 ABI, GNU as, AT&T syntax)
 *
 *  void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *  for (i = 0; i < m; i++)
 *      for (j = 0; j < n; j++) {
 *          for (k = i + 1; k < m; k++)
 *              B[i][j] += A[k][i] * B[k][j];          // A row-major, unit lower triangular
 *          B[i][j] = alpha * B[i][j];
 *      }
 *
 *  Registers (System V): %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
 *
 *  Implementation:
 *    * The j and k loops are exchanged:  for a fixed block of columns the row
 *      B[i][*] is kept in registers and the source rows B[k][*] (k > i, which
 *      are still untouched while row i is being formed) are streamed in with
 *      the scalar A[k][i] broadcast.  This is exactly the order of the original
 *      triple loop, since B[k][*] is only read and B[i][*] is written at the end.
 *    * Column blocking: 8 doubles (2 YMM accumulators), then 4, 2 and 1 wide
 *      tails.  Loads/stores of the result row happen once per block instead of
 *      once per k.
 *    * FMA3 (vfmadd231p*) is used; every AVX2-capable CPU provides FMA3.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd    %xmm0, %ymm15          /* ymm15 = [alpha]*4                */

        movq    %rcx, %r12                     /* r12 = running pointer into B     */
        movq    %rdi, %r8                      /* r8  = rows left (starts at m)    */
        leaq    (,%rdi,8), %rdi                /* rdi = 8*m = step down a col of A */
        leaq    8(%rdi), %rcx                  /* rcx = 8*(m+1) = step along diag A*/
        leaq    (,%rsi,8), %r9                 /* r9  = 8*n = step down a row of B */

        /* %rdx = &A[i][i]  (advances by rcx each outer iteration)                 */

.Lrow:
        leaq    -1(%r8), %r11                  /* r11 = #k = m - i - 1             */
        leaq    (%r12,%r9), %r10               /* r10 = end of current B row       */

        /* ------------------- 8 columns (2 x 256 bit) ------------------- */
.Lb8_test:
        leaq    64(%r12), %rsi
        cmpq    %r10, %rsi
        ja      .Lb4_test
.Lb8_body:
        leaq    (%r12,%r9), %rax               /* rax = &B[i+1][j]                 */
        leaq    (%rdx,%rdi), %rsi              /* rsi = &A[i+1][i]                 */
        vmovupd (%r12), %ymm1
        vmovupd 32(%r12), %ymm2
        movq    %r11, %rbx
        testq   %rbx, %rbx
        jz      .Lb8_scale
.Lb8_loop:
        vbroadcastsd (%rsi), %ymm0
        vfmadd231pd (%rax), %ymm0, %ymm1
        vfmadd231pd 32(%rax), %ymm0, %ymm2
        addq    %rdi, %rsi                     /* A[k][i]  -> A[k+1][i]            */
        addq    %r9, %rax                      /* B[k][j]  -> B[k+1][j]            */
        subq    $1, %rbx
        jnz     .Lb8_loop
.Lb8_scale:
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm1, (%r12)
        vmovupd %ymm2, 32(%r12)
        addq    $64, %r12
        jmp     .Lb8_test

        /* ------------------- 4 columns (1 x 256 bit) ------------------- */
.Lb4_test:
        leaq    32(%r12), %rsi
        cmpq    %r10, %rsi
        ja      .Lb2_test
.Lb4_body:
        leaq    (%r12,%r9), %rax
        leaq    (%rdx,%rdi), %rsi
        vmovupd (%r12), %ymm1
        movq    %r11, %rbx
        testq   %rbx, %rbx
        jz      .Lb4_scale
.Lb4_loop:
        vbroadcastsd (%rsi), %ymm0
        vfmadd231pd (%rax), %ymm0, %ymm1
        addq    %rdi, %rsi
        addq    %r9, %rax
        subq    $1, %rbx
        jnz     .Lb4_loop
.Lb4_scale:
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%r12)
        addq    $32, %r12
        jmp     .Lb4_test

        /* ------------------- 2 columns (1 x 128 bit) ------------------- */
.Lb2_test:
        leaq    16(%r12), %rsi
        cmpq    %r10, %rsi
        ja      .Lb1_test
.Lb2_body:
        leaq    (%r12,%r9), %rax
        leaq    (%rdx,%rdi), %rsi
        vmovupd (%r12), %xmm1
        movq    %r11, %rbx
        testq   %rbx, %rbx
        jz      .Lb2_scale
.Lb2_loop:
        vbroadcastsd (%rsi), %ymm0             /* xmm0 = 2 copies of A[k][i]       */
        vfmadd231pd (%rax), %xmm0, %xmm1
        addq    %rdi, %rsi
        addq    %r9, %rax
        subq    $1, %rbx
        jnz     .Lb2_loop
.Lb2_scale:
        vmulpd  %xmm15, %xmm1, %xmm1
        vmovupd %xmm1, (%r12)
        addq    $16, %r12
        jmp     .Lb2_test

        /* ------------------- 1 column ---------------------------------- */
.Lb1_test:
        cmpq    %r10, %r12
        jae     .Lrow_next
.Lb1_body:
        leaq    (%r12,%r9), %rax
        leaq    (%rdx,%rdi), %rsi
        vmovsd  (%r12), %xmm1
        movq    %r11, %rbx
        testq   %rbx, %rbx
        jz      .Lb1_scale
.Lb1_loop:
        vbroadcastsd (%rsi), %ymm0
        vfmadd231sd (%rax), %xmm0, %xmm1
        addq    %rdi, %rsi
        addq    %r9, %rax
        subq    $1, %rbx
        jnz     .Lb1_loop
.Lb1_scale:
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12)
        addq    $8, %r12
        jmp     .Lb1_test

        /* ------------------- next row --------------------------------- */
.Lrow_next:
        addq    %rcx, %rdx                     /* &A[i][i] -> &A[i+1][i+1]         */
        subq    $1, %r8
        jnz     .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
