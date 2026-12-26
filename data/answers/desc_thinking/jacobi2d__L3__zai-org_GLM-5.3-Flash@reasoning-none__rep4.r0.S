/*
 * jacobi2d - 5-point Jacobi relaxation over an n x n double-precision grid.
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  tsteps -> rdi,  n -> rsi,  A -> rdx,  B -> rcx
 *
 * One time step performs two sweeps:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * for all interior elements 1 <= i, j <= n-2.  Border rows/columns of both
 * matrices are never written, so they keep their initial values.
 *
 * A and B do not overlap.  n >= 3 and tsteps >= 1 at run time.
 */

    .text

/*
 * STENCIL \n, \src, \dst
 *
 * Applies one sweep:  \dst[i][j] = 0.2 * (\src[i][j] + \src[i][j-1]
 *                    + \src[i][j+1] + \src[i-1][j] + \src[i+1][j])
 * for every interior element.
 *
 * \n   - register holding n
 * \src - register holding source matrix base
 * \dst - register holding destination matrix base
 *
 * The inner j loop runs 4-wide with AVX while j <= n-5, then finishes the
 * remaining columns with scalar SSE code.  The ymm15 register must hold
 * the broadcast constant 0.2 when the macro is expanded.
 *
 * Clobbers: rax, rcx, rsi, rdi, r8, r9, r10, r11, ymm0, ymm1.
 */
.macro STENCIL n, src, dst
    lea    -2(\n), %rsi              /* rsi = n-2 : last interior index     */
    lea    -5(\n), %rdi              /* rdi = n-5 : last index for 4-wide   */
                                     /*      vector blocks                  */

    /* Row pointers for the first interior row (i = 1). */
    mov    \src, %r8                 /* r8  = up row      (i-1)             */
    lea    (\src, \n, 8), %r9        /* r9  = current row  (i)              */
    lea    (%r9, \n, 8), %r10        /* r10 = down row    (i+1)             */
    lea    (\dst, \n, 8), %r11       /* r11 = destination row (i)           */

    mov    $1, %rcx                  /* rcx = i = 1                         */

.Lrow\@:
    mov    $1, %rax                  /* rax = j = 1                         */

    /* ---- vectorized interior columns: 4 doubles per iteration ---- */
.Lvec\@:
    cmp    %rdi, %rax                /* j > n-5 ? -> scalar remainder       */
    jg     .Lscl\@
    vmovupd (%r9, %rax, 8), %ymm1    /* center                              */
    vaddpd -8(%r9, %rax, 8), %ymm1, %ymm1   /* + left                        */
    vaddpd 8(%r9, %rax, 8), %ymm1, %ymm1    /* + right                       */
    vmovupd (%r8, %rax, 8), %ymm0    /* up                                  */
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd (%r10, %rax, 8), %ymm0   /* down                                */
    vaddpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1      /* * 0.2                               */
    vmovupd %ymm1, (%r11, %rax, 8)
    add    $4, %rax
    jmp    .Lvec\@

    /* ---- scalar remainder columns ---- */
.Lscl\@:
    cmp    %rsi, %rax                /* j > n-2 ? -> row finished           */
    jg     .Lrowend\@
    vmovsd (%r9, %rax, 8), %xmm1     /* center                              */
    vaddsd -8(%r9, %rax, 8), %xmm1, %xmm1   /* + left                        */
    vaddsd 8(%r9, %rax, 8), %xmm1, %xmm1    /* + right                       */
    vmovsd (%r8, %rax, 8), %xmm0     /* up                                  */
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd (%r10, %rax, 8), %xmm0    /* down                                */
    vaddsd %xmm0, %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1      /* * 0.2                               */
    vmovsd %xmm1, (%r11, %rax, 8)
    inc    %rax
    jmp    .Lscl\@

    /* ---- advance row pointers to the next interior row ---- */
.Lrowend\@:
    mov    %r9, %r8                  /* up      <- current                  */
    mov    %r10, %r9                 /* current <- down                    */
    lea    (\r10, \n, 8), %r10       /* down    += n                       */
    lea    (%r11, \n, 8), %r11       /* dst     += n                       */
    inc    %rcx                      /* ++i                                */
    cmp    %rsi, %rcx                /* i <= n-2 ?                         */
    jle    .Lrow\@
.endm

    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    /* ymm15 = 0.2 in every lane, used by both sweeps. */
    vmovsd       .Lc02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    mov    %rdi, %rbx                /* rbx = tsteps */
    mov    %rsi, %r12                /* r12 = n      */
    mov    %rdx, %r13                /* r13 = A      */
    mov    %rcx, %r14                /* r14 = B      */

.Ltimestep:
    STENCIL %r12, %r13, %r14         /* B = stencil applied to A */
    STENCIL %r12, %r14, %r13         /* A = stencil applied to B */

    dec    %rbx
    jne    .Ltimestep

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@prologue
