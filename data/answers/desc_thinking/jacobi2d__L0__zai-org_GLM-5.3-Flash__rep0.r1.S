/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * AVX implementation.  Inner loop over j is vectorized with 256-bit
 * (4 x double) unaligned loads/stores; the remainder is handled with
 * scalar (64-bit) operations.  The floating-point evaluation order
 * matches the C reference exactly:
 *     0.2 * ((c + l) + r + down + up)
 *
 * Register usage:
 *   %r9  = row stride in bytes (8*n), fixed for the whole run
 *   %rbp = n-1 (row loop bound), fixed for the whole run
 *   %ymm8 (low half %xmm8) = broadcast 0.2, fixed for the whole run
 *   Per phase (src -> dst):
 *     %r10 = src row i-1, %r11 = src row i+1,
 *     %rbx = src row i,   %r14 = dst row i,
 *     %r12 = row index i, %r13 = byte offset of last interior
 *           element of a row = 8*(n-2), constant for the phase,
 *     %r15 = column byte offset within a row, %rax = scratch.
 */

    .text

/*
 * Macro JPHASE src, dst
 * One full sweep: for 1 <= i <= n-2, 1 <= j <= n-2:
 *   dst[i*n+j] = 0.2*(src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                     + src[(i+1)*n+j] + src[(i-1)*n+j])
 */
.macro JPHASE src, dst
    /* %r13 = 8*(n-2): byte offset of the last interior element (j = n-2).
       This value must stay constant for the entire sweep. */
    mov    %rsi, %r13
    sub    $2, %r13
    shl    $3, %r13

    mov    \src, %r10               /* up row for i = 1 (row 0) */
    lea    (\src,%r9,2), %r11       /* down row for i = 1 (row 2) */
    lea    (\src,%r9), %rbx         /* src row for i = 1 */
    lea    (\dst,%r9), %r14         /* dst row for i = 1 */
    mov    $1, %r12                 /* i = 1 */

.Lrow\@:
    mov    $8, %r15                 /* column byte offset, j = 1 */

    /* ---- vectorized part: process 4 j's per iteration ----
       Take a 4-wide vector only if its last written element (at byte
       offset %r15 + 24 = element j+3) is still interior, i.e.
       %r15 + 24 <= %r13.  (Loads may still touch element j+4 = n-1,
       which is always inside the row.) */
    lea    24(%r15), %rax
    cmp    %r13, %rax
    jg     .Lvdone\@
.Lvbody\@:
    vmovupd   (%rbx,%r15), %ymm2    /* center  : src[i][j .. j+3]   */
    vmovupd -8(%rbx,%r15), %ymm1    /* left    : src[i][j-1 .. j+2] */
    vmovupd  8(%rbx,%r15), %ymm3    /* right   : src[i][j+1 .. j+4] */
    vmovupd   (%r11,%r15), %ymm4    /* down    : src[i+1][j .. j+3] */
    vmovupd   (%r10,%r15), %ymm0    /* up      : src[i-1][j .. j+3] */
    vaddpd  %ymm1, %ymm2, %ymm2     /* center + left */
    vaddpd  %ymm3, %ymm2, %ymm2     /*        + right */
    vaddpd  %ymm4, %ymm2, %ymm2     /*        + (i+1 row) */
    vaddpd  %ymm0, %ymm2, %ymm2     /*        + (i-1 row) */
    vmulpd  %ymm8, %ymm2, %ymm2     /*        * 0.2 */
    vmovupd %ymm2, (%r14,%r15)
    add     $32, %r15
    lea     24(%r15), %rax
    cmp     %r13, %rax
    jle     .Lvbody\@
.Lvdone\@:
    /* ---- scalar remainder: 1 to 3 column(s) ---- */
    cmp     %r13, %r15
    jg      .Lsdone\@
.Lsbody\@:
    vmovsd    (%rbx,%r15), %xmm2    /* center */
    vaddsd  -8(%rbx,%r15), %xmm2, %xmm2   /* + left */
    vaddsd   8(%rbx,%r15), %xmm2, %xmm2   /* + right */
    vaddsd    (%r11,%r15), %xmm2, %xmm2   /* + (i+1 row) */
    vaddsd    (%r10,%r15), %xmm2, %xmm2   /* + (i-1 row) */
    vmulsd   %xmm8, %xmm2, %xmm2          /* * 0.2 */
    vmovsd   %xmm2, (%r14,%r15)
    add      $8, %r15
    cmp      %r13, %r15
    jle      .Lsbody\@
.Lsdone\@:
    /* advance one row */
    add    %r9, %r10
    add    %r9, %r11
    add    %r9, %rbx
    add    %r9, %r14
    inc    %r12
    cmp    %rbp, %r12               /* continue while i < n-1 */
    jb     .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 5
jacobi2d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r9
    shl    $3, %r9                  /* %r9 = row stride in bytes = 8*n */
    lea    -1(%rsi), %rbp           /* %rbp = n-1 */
    vbroadcastsd .LC0(%rip), %ymm8  /* %ymm8 (and %xmm8) = 0.2 */

.Ltime_loop:
    JPHASE %rdx, %rcx               /* B <- stencil(A) */
    JPHASE %rcx, %rdx               /* A <- stencil(B) */
    dec    %rdi                     /* tsteps countdown */
    jnz    .Ltime_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2
