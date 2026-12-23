/* jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * 5-point 2-D Jacobi stencil.  AVX (4 doubles/vector) inner loop with a
 * scalar tail, so any runtime n >= 3 works.  The additions are kept in
 * exactly the same order as in the C source (center, left, right, down,
 * up) so results are bit-identical to the scalar reference.
 *
 * Fix vs. previous version: the vector loop was a do-while that executed
 * at least one 4-wide iteration even when the interior width (n-2) was
 * smaller than 4 (n = 3, 4, 5).  That wrote past the interior into the
 * fixed border column/row (and read out of bounds on the last row),
 * corrupting results.  A guard now skips the vector loop entirely when
 * fewer than 4 interior columns remain.
 */

    .text

/* ------------------------------------------------------------------ */
/* STENCIL src, dst                                                    */
/*                                                                     */
/* dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]            */
/*                    + src[i+1][j] + src[i-1][j])                     */
/* for 1 <= i,j <= n-2.                                                */
/*                                                                     */
/* Reads (preserved): \src, \dst base pointers, rsi = n,               */
/*   r13 = 8*n, r14 = n-1, r15 = vector-loop end, ymm15 = 0.2 x4       */
/* Clobbers: rax, rbx, rbp, r9, r10, r11, r12, ymm0                    */
/* ------------------------------------------------------------------ */
.macro STENCIL src, dst
    movq    $1, %r9                         /* i = 1 */
.Lrow\@:
    movq    %r9, %rax
    imulq   %rsi, %rax                      /* rax = i*n */
    leaq    (\src,%rax,8), %rbp             /* rbp = &src[i][0]   */
    leaq    (\dst,%rax,8), %rbx             /* rbx = &dst[i][0]   */
    leaq    (%rbp,%r13), %r12               /* r12 = &src[i+1][0] */
    movq    %rbp, %r11
    subq    %r13, %r11                      /* r11 = &src[i-1][0] */

    movq    $1, %r10                        /* j = 1 */

    /* only enter the 4-wide loop if a full vector fits in the interior */
    cmpq    %r15, %r10                      /* if (1 >= vec_end) ...   */
    jae     .Lscalar\@                      /* ... use the scalar path */

    /* vector loop: 4 doubles per iteration */
.Lvec\@:
    vmovupd (%rbp,%r10,8), %ymm0            /* src[i][j]       */
    vaddpd  -8(%rbp,%r10,8), %ymm0, %ymm0   /* + src[i][j-1]   */
    vaddpd  8(%rbp,%r10,8), %ymm0, %ymm0    /* + src[i][j+1]   */
    vaddpd  (%r12,%r10,8), %ymm0, %ymm0     /* + src[i+1][j]   */
    vaddpd  (%r11,%r10,8), %ymm0, %ymm0     /* + src[i-1][j]   */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2           */
    vmovupd %ymm0, (%rbx,%r10,8)
    addq    $4, %r10
    cmpq    %r15, %r10
    jb      .Lvec\@

    /* scalar tail: remaining (n-2) & 3 columns */
.Lscalar\@:
    cmpq    %r14, %r10                      /* while (j < n-1) */
    jae     .Lrowdone\@
    vmovsd  (%rbp,%r10,8), %xmm0            /* src[i][j]       */
    vaddsd  -8(%rbp,%r10,8), %xmm0, %xmm0   /* + src[i][j-1]   */
    vaddsd  8(%rbp,%r10,8), %xmm0, %xmm0    /* + src[i][j+1]   */
    vaddsd  (%r12,%r10,8), %xmm0, %xmm0     /* + src[i+1][j]   */
    vaddsd  (%r11,%r10,8), %xmm0, %xmm0     /* + src[i-1][j]   */
    vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2           */
    vmovsd  %xmm0, (%rbx,%r10,8)
    incq    %r10
    jmp     .Lscalar\@

.Lrowdone\@:
    incq    %r9
    cmpq    %r14, %r9                       /* while (i < n-1) */
    jb      .Lrow\@
.endm

/* ------------------------------------------------------------------ */
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r13
    shlq    $3, %r13                        /* r13 = 8*n (row stride, bytes) */
    leaq    -1(%rsi), %r14                  /* r14 = n-1 (i/j loop bound)    */
    movq    %rsi, %r15
    subq    $2, %r15                        /* r15 = n-2 (interior width)    */
    andq    $-4, %r15
    incq    %r15                            /* r15 = 1 + ((n-2) & ~3)        */
    vbroadcastsd .LC0(%rip), %ymm15         /* ymm15 = {0.2, 0.2, 0.2, 0.2}  */

    xorq    %r8, %r8                        /* t = 0 */
.Ltloop:
    STENCIL %rdx,%rcx                       /* B <- stencil(A) */
    STENCIL %rcx,%rdx                       /* A <- stencil(B) */
    incq    %r8
    cmpq    %rdi, %r8                       /* while (t < tsteps) */
    jb      .Ltloop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
