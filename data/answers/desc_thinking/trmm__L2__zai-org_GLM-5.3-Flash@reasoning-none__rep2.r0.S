/* call-id: 126366 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes   B := alpha * A^T * B   for an m x m unit lower triangular A
 * and an m x n B, both row-major.  Only A[k][i] with k > i are read
 * (the implicit diagonal of A is 1).
 *
 * Derivation:
 *   (A^T B)[i][j] = sum_k A[k][i] * B[k][j]
 *                 = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
 *   =>  B[i][:] := alpha * ( B[i][:] + sum_{k>i} A[k][i] * B[k][:] )
 *
 * Rows are processed in increasing i ("left-looking").  When row i is
 * updated, all source rows k > i still contain their original values,
 * so each row of B is read in its old form and written exactly once
 * (except by its own update), and no row is ever read after modification.
 *
 * The k-loop is vectorized over the columns j of B with AVX (256-bit,
 * 4 doubles).  Large column runs use 16-column tiles (4 independent
 * accumulators), the rest use 4-column tiles, and the final n % 4 < 4
 * columns use masked loads/stores (vmaskmovpd) so that no element
 * outside the matrix is ever touched.  Uses AVX/AVX2 only (no AVX-512,
 * no FMA3), no function calls, all sizes are runtime arguments.
 *
 * Registers (callee-saved rbx, rbp are pushed):
 *   r10 = 8*m (A row stride)      r11 = 8*n (B row stride)
 *   r9  = 8*m + 8 (per-row advance of r8)
 *   r8  = &A[i+1][i]  (address of first source coefficient for row i)
 *   rbp = pointer into row i of B (advanced to next row automatically)
 *   rbx = m-1-i (number of source rows)   rdx = rows remaining
 *   ymm15 = alpha broadcast, ymm14 = tail column mask
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbp
        pushq   %rbx

        /* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
        vbroadcastsd %xmm0, %ymm15           /* ymm15 = alpha              */
        movq    %rdi, %r10
        shlq    $3, %r10                     /* r10 = strA = 8*m           */
        movq    %rsi, %r11
        shlq    $3, %r11                     /* r11 = strB = 8*n           */
        leaq    8(%rdx,%r10), %r9            /* r9  = strA + 8             */
        leaq    (%rdx,%r10), %r8             /* r8  = &A[1][0]             */
        movq    %rcx, %rbp                   /* rbp = B (row 0)            */
        leaq    -1(%rdi), %rbx               /* rbx = kcount = m-1         */
        movq    %rdi, %rdx                   /* rdx = row counter          */

        /* Build the tail mask once (used whenever n % 4 != 0).
           r11's bits 3..4 hold (n & 3) shifted into place.            */
        movl    %r11d, %ecx
        andl    $24, %ecx                    /* ecx = 8*(n % 4)            */
        jz      .Lno_mask
        subl    $8, %ecx
        shlq    $2, %rcx                     /* rcx = 32*((n%4) - 1)       */
        leaq    .Lmasktab(%rip), %rax
        vmovdqu (%rax,%rcx), %ymm14
.Lno_mask:

.Lrow_loop:                                  /* -------- process row i ---- */

        /* ---- tiles of 16 columns (4 vector accumulators) ---- */
        movq    %r11, %rsi
        shrq    $7, %rsi                     /* rsi = number of 16-tiles   */
        jz      .Lno16
.Lt16:
        vmovupd   (%rbp), %ymm0              /* acc0..3 = B[i][j..j+15]    */
        vmovupd 32(%rbp), %ymm1
        vmovupd 64(%rbp), %ymm2
        vmovupd 96(%rbp), %ymm3
        leaq    (%rbp,%r11), %rdi            /* rdi = source row k = i+1   */
        movq    %r8, %rax                    /* rax = &A[i+1][i]           */
        movq    %rbx, %rcx                   /* rcx = kcount = m-1-i       */
        testq   %rcx, %rcx
        je      .Lf16
.Lk16:
        vbroadcastsd (%rax), %ymm12         /* c = A[k][i]                */
        vmovupd    (%rdi), %ymm8
        vmulpd  %ymm12, %ymm8,  %ymm8       /* B[k] * c                   */
        vaddpd  %ymm8,  %ymm0,  %ymm0
        vmovupd 32(%rdi), %ymm9
        vmulpd  %ymm12, %ymm9,  %ymm9
        vaddpd  %ymm9,  %ymm1,  %ymm1
        vmovupd 64(%rdi), %ymm10
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2,  %ymm2
        vmovupd 96(%rdi), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3,  %ymm3
        addq    %r10, %rax                  /* next A[k][i] (k++)         */
        addq    %r11, %rdi                  /* next source row            */
        decq    %rcx
        jnz     .Lk16
.Lf16:
        vmulpd  %ymm15, %ymm0, %ymm0        /* scale by alpha             */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0,   (%rbp)
        vmovupd %ymm1, 32(%rbp)
        vmovupd %ymm2, 64(%rbp)
        vmovupd %ymm3, 96(%rbp)
        addq    $128, %rbp
        decq    %rsi
        jnz     .Lt16
.Lno16:

        /* ---- tiles of 4 columns ---- */
        movq    %r11, %rsi
        shrq    $5, %rsi
        andl    $3, %esi                    /* rsi = ((n%16)/4) tiles     */
        jz      .Lno4
.Lt4:
        vmovupd (%rbp), %ymm0
        leaq    (%rbp,%r11), %rdi
        movq    %r8, %rax
        movq    %rbx, %rcx
        testq   %rcx, %rcx
        je      .Lf4
.Lk4:
        vbroadcastsd (%rax), %ymm12
        vmovupd (%rdi), %ymm8
        vmulpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    %r10, %rax
        addq    %r11, %rdi
        decq    %rcx
        jnz     .Lk4
.Lf4:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rbp)
        addq    $32, %rbp
        decq    %rsi
        jnz     .Lt4
.Lno4:

        /* ---- remaining 1..3 columns (masked, only when n%4 != 0) ---- */
        testq   $24, %r11
        jz      .Lnotail
        vmaskmovpd (%rbp), %ymm14, %ymm0    /* acc = tail cols of B[i]    */
        leaq    (%rbp,%r11), %rdi
        movq    %r8, %rax
        movq    %rbx, %rcx
        testq   %rcx, %rcx
        je      .Lftail
.Lktail:
        vbroadcastsd (%rax), %ymm12
        vmaskmovpd (%rdi), %ymm14, %ymm8    /* masked-off lanes read 0    */
        vmulpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    %r10, %rax
        addq    %r11, %rdi
        decq    %rcx
        jnz     .Lktail
.Lftail:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm14, (%rbp)    /* masked-off lanes untouched */
        movq    %r11, %rax
        andq    $24, %rax                   /* 8 * (n % 4) tail bytes     */
        addq    %rax, %rbp                  /* rbp now = start of row i+1 */
.Lnotail:
        /* rbp always ends the row at B_row(i) + 8n, i.e. next row start */

        addq    %r9,  %r8                   /* &A[i+1][i] -> &A[i+2][i+1] */
        decq    %rbx                        /* one fewer source row       */
        decq    %rdx
        jnz     .Lrow_loop

        vzeroupper
        popq    %rbx
        popq    %rbp
        ret
.size   trmm, .-trmm

        .section .rodata
        .p2align 5
/* 256-bit masks for the last 1..3 columns of a row (sign bits select) */
.Lmasktab:
        .quad   -1, 0, 0, 0                 /* 1 tail column  */
        .quad   -1, -1, 0, 0                /* 2 tail columns */
        .quad   -1, -1, -1, 0               /* 3 tail columns */

        .section .note.GNU-stack,"",@progbits
