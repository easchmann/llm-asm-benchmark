/* jacobi2d: 5-point Jacobi stencil, x86-64 / AVX
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *   }
 *
 * call-id: 683681
 */

    .text

/* ------------------------------------------------------------------
 * STEN  sb, db   -- one half sweep:  db[i][j] = 0.2*(stencil of sb)
 *
 * Inputs (set up by the caller code):
 *   \sb  : base pointer of source matrix
 *   \db  : base pointer of destination matrix
 *   %rbp : row stride in bytes      = n*8
 *   %r9  : scalar j-byte limit      = (n-1)*8
 *   %r10 : 8-wide  j-byte limit     = (n-1)*8 - 64
 *   %r11 : 4-wide  j-byte limit     = (n-1)*8 - 32
 *   %r15 : n
 *   %ymm15 : { 0.2, 0.2, 0.2, 0.2 }
 *   %xmm14 : 0.2
 *
 * Clobbers: %rax %rcx %rdx %rsi %rdi %r8, %ymm0-%ymm5
 *
 * The summation order is exactly
 *    (((( c + left ) + right ) + down ) + up ) * 0.2
 * so results are bit-identical to the reference C code.
 * ------------------------------------------------------------------ */
.macro STEN sb, db
    lea     (\sb,%rbp), %rsi        /* source row i, starting at i = 1 */
    lea     (\db,%rbp), %rdi        /* dest   row i, starting at i = 1 */
    mov     %r15, %rcx
    sub     $2, %rcx                /* number of interior rows = n-2 (>=1) */

.Lirow\@:
    mov     %rsi, %rax
    sub     %rbp, %rax              /* row i-1 */
    mov     %rsi, %rdx
    add     %rbp, %rdx              /* row i+1 */
    mov     $8, %r8                 /* byte offset of column j, j starts at 1 */

    /* ---- 8 doubles (two ymm) per iteration ---- */
.Lv8_\@:
    cmp     %r10, %r8
    jg      .Lv4_\@
    vmovupd   (%rsi,%r8), %ymm0
    vmovupd 32(%rsi,%r8), %ymm4
    vaddpd  -8(%rsi,%r8), %ymm0, %ymm0
    vaddpd  24(%rsi,%r8), %ymm4, %ymm4
    vaddpd   8(%rsi,%r8), %ymm0, %ymm0
    vaddpd  40(%rsi,%r8), %ymm4, %ymm4
    vaddpd    (%rdx,%r8), %ymm0, %ymm0
    vaddpd  32(%rdx,%r8), %ymm4, %ymm4
    vaddpd    (%rax,%r8), %ymm0, %ymm0
    vaddpd  32(%rax,%r8), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm0,   (%rdi,%r8)
    vmovupd %ymm4, 32(%rdi,%r8)
    add     $64, %r8
    jmp     .Lv8_\@

    /* ---- at most one 4-double pass ---- */
.Lv4_\@:
    cmp     %r11, %r8
    jg      .Ls_\@
    vmovupd   (%rsi,%r8), %ymm0
    vaddpd  -8(%rsi,%r8), %ymm0, %ymm0
    vaddpd   8(%rsi,%r8), %ymm0, %ymm0
    vaddpd    (%rdx,%r8), %ymm0, %ymm0
    vaddpd    (%rax,%r8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8)
    add     $32, %r8

    /* ---- scalar tail ---- */
.Ls_\@:
    cmp     %r9, %r8
    jge     .Lerow\@
    vmovsd    (%rsi,%r8), %xmm0
    vaddsd  -8(%rsi,%r8), %xmm0, %xmm0
    vaddsd   8(%rsi,%r8), %xmm0, %xmm0
    vaddsd    (%rdx,%r8), %xmm0, %xmm0
    vaddsd    (%rax,%r8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r8)
    add     $8, %r8
    jmp     .Ls_\@

.Lerow\@:
    add     %rbp, %rsi
    add     %rbp, %rdi
    dec     %rcx
    jnz     .Lirow\@
.endm

/* ------------------------------------------------------------------ */

    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              /* tsteps */
    mov     %rsi, %r15              /* n      */
    mov     %rdx, %r12              /* A      */
    mov     %rcx, %r13              /* B      */

    test    %r14, %r14
    jle     .Lret                   /* nothing to do */
    cmp     $3, %r15
    jl      .Lret                   /* no interior points */

    mov     %r15, %rbp
    shl     $3, %rbp                /* stride = n*8 bytes */
    lea     -8(%rbp), %r9           /* (n-1)*8      : scalar limit  */
    lea     -64(%r9), %r10          /* (n-1)*8 - 64 : 8-wide limit  */
    lea     -32(%r9), %r11          /* (n-1)*8 - 32 : 4-wide limit  */

    vbroadcastsd .Lc02(%rip), %ymm15
    vmovsd       .Lc02(%rip), %xmm14

.Ltstep:
    STEN    %r12, %r13              /* B <- stencil(A) */
    STEN    %r13, %r12              /* A <- stencil(B) */
    dec     %r14
    jnz     .Ltstep

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
