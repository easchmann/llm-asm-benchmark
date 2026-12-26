/*
 * trmm:  B <- alpha * tril_unit(A) * B   (in place on B)
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   A : m x m, row major, unit lower triangular; only A[k][i] with k > i is used.
 *   B : m x n, row major; on exit
 *       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 *   Rows of B are processed in increasing i, so every row k > i that is read is
 *   still in its input state when row i is computed.
 *
 * Register map (System V AMD64):
 *   in   : %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
 *   %r8   = 8*m                 byte stride of a row of A
 *   %r9   = 8*n                 byte stride of a row of B (== end of a row)
 *   %r12  = 8*n & ~31           bytes covered by the 4-wide AVX loop
 *   %ymm14 = [alpha]*4          (%xmm14 = [a,a], its low double = a)
 *   %rbx  = rows left incl. current (= m - i)
 *   %r10  = &A[i+1][i]          (advance + 8*m + 8 per row)
 *   %r11  = &B[i][0]            (advance + 8*n per row)
 *   %rax  = byte offset of the current column block inside the row
 *   %rdi  = k-count for this row (= m-1-i); RELOADED for every column block
 *           because the k-loop decrements it to zero.
 *   %rdx  = walking &A[k][i]     %rcx = walking &B[k][j]
 *   %ymm13,%ymm11 = accumulators   %ymm12,%ymm0 = scratch
 */

        .text
        .p2align 4,,15
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        /* ---------- setup ------------------------------------------- */
        movq    %rdi, %r8
        shlq    $3, %r8                 /* r8  = 8*m  (A row stride)    */
        movq    %rsi, %r9
        shlq    $3, %r9                 /* r9  = 8*n  (B row stride)    */
        movq    %r9, %r12
        andq    $-32, %r12              /* r12 = 32*floor(n/4)          */

        movq    %rdi, %rbx              /* rbx = rows left = m          */
        movq    %rcx, %r11              /* r11 = &B[0][0]               */
        leaq    (%rdx,%r8), %r10        /* r10 = &A[1][0]               */

        vmovddup %xmm0, %xmm14          /* xmm14 = [a,a]                */
        vinsertf128 $1, %xmm14, %ymm14, %ymm14  /* ymm14 = [a,a,a,a]  */

        /* ---------- row loop: i = 0 .. m-1 (rbx counts down) --------- */
.Lrow:
        xorl    %eax, %eax              /* column byte offset in the row */

        /* ---- 8 columns at a time, two accumulators ------------------ */
.Lavx8_check:
        leaq    64(%rax), %rsi
        cmpq    %r12, %rsi
        ja      .Lavx4_check            /* fewer than 8 columns in region */
        leaq    -1(%rbx), %rdi          /* k-count = m-1-i               */
        vmovupd (%r11,%rax), %ymm13     /* acc0 = B[i][j..j+3]           */
        vmovupd 32(%r11,%rax), %ymm11   /* acc1 = B[i][j+4..j+7]         */
        testq   %rdi, %rdi
        jz      .Lavx8_kdone            /* m == 1 or i == m-1: no k-loop */
        movq    %r10, %rdx              /* rdx = &A[i+1][i]              */
        leaq    (%r11,%rax), %rcx
        addq    %r9, %rcx               /* rcx = &B[i+1][j]              */
.Lavx8_k:
        vbroadcastsd (%rdx), %ymm12     /* ymm12 = [A[k][i]] * 4         */
        vmulpd  (%rcx), %ymm12, %ymm0
        vaddpd  %ymm0, %ymm13, %ymm13
        vmulpd  32(%rcx), %ymm12, %ymm0
        vaddpd  %ymm0, %ymm11, %ymm11
        addq    %r8, %rdx               /* next row of A                 */
        addq    %r9, %rcx               /* next row of B                 */
        decq    %rdi
        jnz     .Lavx8_k
.Lavx8_kdone:
        vmulpd  %ymm14, %ymm13, %ymm13  /* * alpha                       */
        vmulpd  %ymm14, %ymm11, %ymm11
        vmovupd %ymm13, (%r11,%rax)
        vmovupd %ymm11, 32(%r11,%rax)
        addq    $64, %rax
        jmp     .Lavx8_check

        /* ---- 4 columns --------------------------------------------- */
.Lavx4_check:
        cmpq    %r12, %rax
        jae     .Ltail2
        leaq    -1(%rbx), %rdi          /* reload k-count per column block */
        vmovupd (%r11,%rax), %ymm13     /* acc = B[i][j..j+3]            */
        testq   %rdi, %rdi
        jz      .Lavx4_kdone
        movq    %r10, %rdx
        leaq    (%r11,%rax), %rcx
        addq    %r9, %rcx
.Lavx4_k:
        vbroadcastsd (%rdx), %ymm12     /* A[k][i] broadcast to 4 lanes  */
        vmulpd  (%rcx), %ymm12, %ymm12  /* A[k][i] * B[k][j..j+3]        */
        vaddpd  %ymm12, %ymm13, %ymm13
        addq    %r8, %rdx
        addq    %r9, %rcx
        decq    %rdi
        jnz     .Lavx4_k
.Lavx4_kdone:
        vmulpd  %ymm14, %ymm13, %ymm13
        vmovupd %ymm13, (%r11,%rax)
        addq    $32, %rax
        jmp     .Lavx4_check

        /* ---- tail: 2 columns --------------------------------------- */
.Ltail2:
        leaq    16(%rax), %rsi
        cmpq    %r9, %rsi
        ja      .Ltail1                 /* fewer than 2 columns left     */
        leaq    -1(%rbx), %rdi
        vmovupd (%r11,%rax), %xmm13     /* acc = B[i][j..j+1]            */
        testq   %rdi, %rdi
        jz      .Ltail2_kdone
        movq    %r10, %rdx
        leaq    (%r11,%rax), %rcx
        addq    %r9, %rcx
.Ltail2_k:
        vbroadcastsd (%rdx), %ymm12     /* low 128 bits hold [a,a]       */
        vmulpd  (%rcx), %xmm12, %xmm12
        vaddpd  %xmm12, %xmm13, %xmm13
        addq    %r8, %rdx
        addq    %r9, %rcx
        decq    %rdi
        jnz     .Ltail2_k
.Ltail2_kdone:
        vmulpd  %xmm14, %xmm13, %xmm13  /* low 128 bits hold [a,a]       */
        vmovupd %xmm13, (%r11,%rax)
        addq    $16, %rax

        /* ---- tail: single column ----------------------------------- */
.Ltail1:
        leaq    8(%rax), %rsi
        cmpq    %r9, %rsi
        ja      .Lrow_done              /* no column left                */
        leaq    -1(%rbx), %rdi
        vmovsd  (%r11,%rax), %xmm13     /* acc = B[i][j]                 */
        testq   %rdi, %rdi
        jz      .Ltail1_kdone
        movq    %r10, %rdx
        leaq    (%r11,%rax), %rcx
        addq    %r9, %rcx
.Ltail1_k:
        vmovsd  (%rdx), %xmm12
        vmulsd  (%rcx), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm13, %xmm13
        addq    %r8, %rdx
        addq    %r9, %rcx
        decq    %rdi
        jnz     .Ltail1_k
.Ltail1_kdone:
        vmulsd  %xmm14, %xmm13, %xmm13  /* low 64 bits hold alpha        */
        vmovsd  %xmm13, (%r11,%rax)

        /* ---- next row ---------------------------------------------- */
.Lrow_done:
        addq    %r8, %r10               /* &A[i+2][i+1] = &A[i+1][i] + 8*m + 8 */
        addq    $8, %r10
        addq    %r9, %r11               /* &B[i+1][0]                    */
        decq    %rbx
        jnz     .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section        .note.GNU-stack,"",@progbits
