/* ------------------------------------------------------------------
   void trmm(long m, long n, double alpha, const double *A, double *B)

   B <- alpha * A^T * B          (in place; B is m x n, A is m x m)

   A is unit lower triangular, row-major:
        A[k][i] == A[8*(k*m + i)]
        A[i][i] = 1 (implicit, never read), only k > i is used,
        entries above the diagonal are junk and are never read.

   C[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )

   Rows are processed in ASCENDING i, so the still-needed input rows
   k > i are never overwritten before use (B is overwritten in place).
   Column blocks are independent, so the column loop is outer.

   x86-64, System V ABI, GNU as (AT&T), AVX/AVX2 (no AVX-512, no FMA).

   Register map
     entry:   %rdi=m  %rsi=n  %xmm0=alpha  %rdx=A  %rcx=B
     body:    %rbx  = SB = 8*n
              %r12  = SA = 8*m
              %r13  = D  = 8*m*n
              %r14  = B + 8*(n&~7)   (end of 8-column blocks)
              %rdi  = B + 8*(n&~3)   (end of vectorized columns)
              %rsi  = B + 8*n        (end of all columns)
              %r15  = A
              %rax  = pCol   (current column block base)
              %rdx  = endRows = pCol + D
              %r8   = pRow   (B[i][j])
              %r9   = diagonal pointer A[i][i] = A + 8*i*(m+1)
              %r10  = pKB    (B[k][j])
              %r11  = pKA    (A[k][i])
              %ymm7 = alpha broadcast
              %xmm0 = alpha  (MUST NOT be clobbered: %ymm0 is never used)
              %ymm5,%ymm6 = 8-column accumulators
              %ymm3,%ymm4 = loads of B[k][*]
              %ymm2       = broadcast of A[k][i]
   ------------------------------------------------------------------ */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (,%rdi,8), %r12            /* r12 = SA = 8*m             */
        leaq    (,%rsi,8), %rbx            /* rbx = SB = 8*n             */
        movq    %rdi, %rax
        imulq   %rsi, %rax                 /* m*n                        */
        shlq    $3, %rax                   /* 8*m*n                      */
        movq    %rax, %r13                 /* r13 = D = 8*m*n            */
        movq    %rdx, %r15                 /* r15 = A                    */

        movq    %rsi, %rax
        andq    $-8, %rax                  /* n & ~7                     */
        leaq    (%rcx,%rax,8), %r14        /* r14 = B + 8*(n&~7)         */
        movq    %rsi, %rdx
        andq    $-4, %rdx                  /* n & ~3                     */
        leaq    (%rcx,%rdx,8), %rdi        /* rdi = B + 8*(n&~3)         */
        leaq    (%rcx,%rbx), %rsi          /* rsi = B + 8*n (past end)   */
        vbroadcastsd %xmm0, %ymm7          /* ymm7 = alpha x 4           */
        /* NOTE: %ymm0/%ymm1 must never be written: %xmm0 keeps alpha   */

        movq    %rcx, %rax                 /* pCol = B                   */

/* ---------- phase 1 : 8 columns at a time (2 x 4 doubles) ---------- */
.L8_test:
        cmpq    %r14, %rax
        jae     .L4_test
        leaq    (%rax,%r13), %rdx          /* endRows = pCol + D         */
        movq    %rax, %r8                  /* pRow = pCol                */
        movq    %r15, %r9                  /* A[0][0]                    */
.L8_rows:
        cmpq    %rdx, %r8
        jae     .L8_col
        vmovupd (%r8), %ymm5               /* B[i][j .. j+3]             */
        vmovupd 32(%r8), %ymm6             /* B[i][j+4 .. j+7]           */
        leaq    (%r8,%rbx), %r10           /* pKB = B[i+1][j]            */
        leaq    (%r9,%r12), %r11           /* pKA = A[i+1][i]            */
.L8_k:
        cmpq    %rdx, %r10
        jae     .L8_rowend
        vbroadcastsd (%r11), %ymm2         /* A[k][i] -> 4 copies        */
        vmulpd  (%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5        /* acc0 += A[k][i]*B[k][j..]  */
        vmulpd  32(%r10), %ymm2, %ymm4
        vaddpd  %ymm4, %ymm6, %ymm6        /* acc1 += A[k][i]*B[k][j+4]  */
        addq    %rbx, %r10                 /* next row of B              */
        addq    %r12, %r11                 /* next row of A column i     */
        jmp     .L8_k
.L8_rowend:
        vmulpd  %ymm7, %ymm5, %ymm5        /* * alpha                    */
        vmulpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm5, (%r8)
        vmovupd %ymm6, 32(%r8)             /* store B[i][j .. j+7]       */
        addq    %rbx, %r8                  /* next row of B              */
        leaq    8(%r9,%r12), %r9           /* next diagonal A[i+1][i+1]  */
        jmp     .L8_rows
.L8_col:
        addq    $64, %rax                  /* next 8-column block        */
        jmp     .L8_test

/* ---------- phase 2 : one 4-column block (iff n%8 >= 4) ------------ */
.L4_test:
        cmpq    %rdi, %rax
        jae     .Lsc_test
        leaq    (%rax,%r13), %rdx
        movq    %rax, %r8
        movq    %r15, %r9
.L4_rows:
        cmpq    %rdx, %r8
        jae     .L4_col
        vmovupd (%r8), %ymm5               /* B[i][j .. j+3]             */
        leaq    (%r8,%rbx), %r10
        leaq    (%r9,%r12), %r11
.L4_k:
        cmpq    %rdx, %r10
        jae     .L4_rowend
        vbroadcastsd (%r11), %ymm2
        vmulpd  (%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    %rbx, %r10
        addq    %r12, %r11
        jmp     .L4_k
.L4_rowend:
        vmulpd  %ymm7, %ymm5, %ymm5        /* * alpha                    */
        vmovupd %ymm5, (%r8)
        addq    %rbx, %r8
        leaq    8(%r9,%r12), %r9
        jmp     .L4_rows
.L4_col:
        addq    $32, %rax                  /* past the 4-column block    */

/* ---------- phase 3 : scalar tail, 0..3 columns ------------------- */
.Lsc_test:
        cmpq    %rsi, %rax
        jae     .Ldone
        leaq    (%rax,%r13), %rdx          /* endRows = pCol + D         */
        movq    %rax, %r8
        movq    %r15, %r9
.Lsc_rows:
        cmpq    %rdx, %r8
        jae     .Lsc_col
        vmovsd  (%r8), %xmm1               /* B[i][j]                    */
        leaq    (%r8,%rbx), %r10
        leaq    (%r9,%r12), %r11
.Lsc_k:
        cmpq    %rdx, %r10
        jae     .Lsc_rowend
        vmovsd  (%r11), %xmm2
        vmulsd  (%r10), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1        /* acc += A[k][i]*B[k][j]     */
        addq    %rbx, %r10
        addq    %r12, %r11
        jmp     .Lsc_k
.Lsc_rowend:
        vmulsd  %xmm0, %xmm1, %xmm1        /* * alpha (%xmm0 preserved)  */
        vmovsd  %xmm1, (%r8)
        addq    %rbx, %r8
        leaq    8(%r9,%r12), %r9
        jmp     .Lsc_rows
.Lsc_col:
        addq    $8, %rax                   /* next column                */
        jmp     .Lsc_test

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
