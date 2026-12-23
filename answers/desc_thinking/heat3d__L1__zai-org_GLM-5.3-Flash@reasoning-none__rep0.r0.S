/* ===================================================================
 * heat3d -- double precision 3D heat stencil (7-point Jacobi).
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * For tsteps iterations:
 *   for every interior cell (i,j,k), 1 <= i,j,k <= n-2:
 *     B[i][j][k] = A[i][j][k]
 *                + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *   then the identical update computed from B into A.
 * Boundary cells of both arrays are never written.
 *
 * The k axis is contiguous and is processed with 256-bit AVX moves
 * (4 cells per iteration); the last 0..3 cells of every row use the
 * AVX scalar path.  No FP reassociation or fusion is done, so each
 * cell is evaluated in exactly the operation order of the scalar
 * definition above.  Only SSE2/AVX instructions are used.
 * =================================================================== */

        .text

/* -------------------------------------------------------------------
 * SWEEP src, dst : one complete Jacobi sweep.
 *
 * Fixed inputs (set up once by heat3d):
 *   rsi = m = n-2        (interior cells per dimension)
 *   r8  =  8n            (row stride, bytes)
 *   r9  = -8n
 *   r10 =  8n*n          (plane stride, bytes)
 *   r11 = -8n*n
 *   ymm15 = broadcast 0.125
 * Scratch: rbx = p, rbp = q, rax = k count, rcx = j, rdx = i, ymm0-7.
 * ------------------------------------------------------------------- */
.macro  SWEEP src, dst
        /* p -> cell (1,1,1) of the source, q -> cell (1,1,1) of dest  */
        leaq    (%\src,%r10), %rbx      /* + 8n^2                     */
        addq    %r8, %rbx               /* + 8n                       */
        addq    $8, %rbx                /* + 8                        */
        leaq    (%\dst,%r10), %rbp
        addq    %r8, %rbp
        addq    $8, %rbp

        movq    %rsi, %rdx              /* i rows remaining           */
.Li\@:
        movq    %rsi, %rcx              /* j rows remaining           */
.Lj\@:
        movq    %rsi, %rax              /* k cells remaining in row   */
.Lv\@:
        cmpq    $4, %rax
        jl      .Lsc\@                  /* fewer than 4 cells left    */
        vmovupd (%rbx), %ymm0           /* c                          */
        vaddpd  %ymm0, %ymm0, %ymm7     /* 2c                         */
        vmovupd 8(%rbx), %ymm1          /* x[i][j][k+1]               */
        vsubpd  %ymm7, %ymm1, %ymm1     /* (k+1) - 2c                 */
        vaddpd  -8(%rbx), %ymm1, %ymm1  /* + (k-1)                    */
        vmulpd  %ymm15, %ymm1, %ymm1    /* Tk = 0.125*(...)           */
        vmovupd (%rbx,%r8), %ymm3       /* x[i][j+1][k]               */
        vsubpd  %ymm7, %ymm3, %ymm3     /* (j+1) - 2c                 */
        vaddpd  (%rbx,%r9), %ymm3, %ymm3 /* + (j-1)                   */
        vmulpd  %ymm15, %ymm3, %ymm3    /* Tj                         */
        vmovupd (%rbx,%r10), %ymm5      /* x[i+1][j][k]               */
        vsubpd  %ymm7, %ymm5, %ymm5     /* (i+1) - 2c                 */
        vaddpd  (%rbx,%r11), %ymm5, %ymm5 /* + (i-1)                  */
        vmulpd  %ymm15, %ymm5, %ymm5    /* Ti                         */
        vaddpd  %ymm5, %ymm0, %ymm0     /* c + Ti                     */
        vaddpd  %ymm3, %ymm0, %ymm0     /* + Tj                       */
        vaddpd  %ymm1, %ymm0, %ymm0     /* + Tk                       */
        vmovupd %ymm0, (%rbp)           /* store 4 cells              */
        addq    $32, %rbx
        addq    $32, %rbp
        subq    $4, %rax
        jmp     .Lv\@
.Lsc\@:
        testq   %rax, %rax
        jz      .Lrd\@                  /* row complete               */
.Lsl\@:
        vmovsd  (%rbx), %xmm0           /* c                          */
        vaddsd  %xmm0, %xmm0, %xmm7     /* 2c                         */
        vmovsd  8(%rbx), %xmm1          /* x[i][j][k+1]               */
        vsubsd  %xmm7, %xmm1, %xmm1     /* (k+1) - 2c                 */
        vaddsd  -8(%rbx), %xmm1, %xmm1  /* + (k-1)                    */
        vmulsd  Q125(%rip), %xmm1, %xmm1 /* Tk                        */
        vmovsd  (%rbx,%r8), %xmm3       /* x[i][j+1][k]               */
        vsubsd  %xmm7, %xmm3, %xmm3     /* (j+1) - 2c                 */
        vaddsd  (%rbx,%r9), %xmm3, %xmm3 /* + (j-1)                   */
        vmulsd  Q125(%rip), %xmm3, %xmm3 /* Tj                        */
        vmovsd  (%rbx,%r10), %xmm5      /* x[i+1][j][k]               */
        vsubsd  %xmm7, %xmm5, %xmm5     /* (i+1) - 2c                 */
        vaddsd  (%rbx,%r11), %xmm5, %xmm5 /* + (i-1)                 */
        vmulsd  Q125(%rip), %xmm5, %xmm5 /* Ti                        */
        vaddsd  %xmm5, %xmm0, %xmm0     /* c + Ti                     */
        vaddsd  %xmm3, %xmm0, %xmm0     /* + Tj                       */
        vaddsd  %xmm1, %xmm0, %xmm0     /* + Tk                       */
        vmovsd  %xmm0, (%rbp)
        addq    $8, %rbx
        addq    $8, %rbp
        decq    %rax
        jnz     .Lsl\@
.Lrd\@:
        addq    $16, %rbx               /* advanced 8m inside the row,*/
        addq    $16, %rbp               /* 8m+16 = 8n -> next j row   */
        decq    %rcx
        jnz     .Lj\@
        addq    %r8, %rbx               /* after row (i, n-2) we stand*/
        addq    %r8, %rbx               /* on (i, n-1): +2*8n reaches */
        addq    %r8, %rbp               /* the next i row             */
        addq    %r8, %rbp
        decq    %rdx
        jnz     .Li\@
.endm

        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B                     */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdx, %r12              /* A                          */
        movq    %rcx, %r13              /* B                          */

        /* byte strides */
        movq    %rsi, %r8
        shlq    $3, %r8                 /* r8  =  8n                  */
        movq    %r8, %r9
        negq    %r9                     /* r9  = -8n                  */
        movq    %r8, %r10
        imulq   %rsi, %r10              /* r10 = 8n*n                 */
        movq    %r10, %r11
        negq    %r11                    /* r11 = -8n*n                */

        subq    $2, %rsi                /* rsi = m = n-2              */

        /* ymm15 = {0.125, 0.125, 0.125, 0.125}                        */
        vmovddup    Q125(%rip), %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        testq   %rdi, %rdi
        jz      .Ldone

.Ltstep:
        SWEEP   r12, r13                /* B <- stencil(A)            */
        SWEEP   r13, r12                /* A <- stencil(B)            */
        decq    %rdi
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size heat3d, . - heat3d

        .section .rodata
        .p2align 3
Q125:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
