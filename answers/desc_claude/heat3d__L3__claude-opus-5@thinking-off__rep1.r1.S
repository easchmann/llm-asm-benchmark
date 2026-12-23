/* heat3d -- Polybench-style 3-D heat equation stencil, x86-64 AVX2
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Arrays are n x n x n, last index fastest: (i,j,k) at (i*n + j)*n + k.
 *
 * Repeat tsteps times:
 *   for 1 <= i,j,k <= n-2:
 *     B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *                + A[i][j][k];
 *   then the same sweep from B back into A.
 * Boundary elements of both arrays are never written.
 *
 * The innermost (unit-stride) k loop is vectorized 4 doubles at a time
 * with AVX; the 1..3 trailing elements use vmaskmovpd so that boundary
 * elements are not touched.  FMA is deliberately not used, so every
 * rounding step matches the plain scalar expression.
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * NOTE on the frame: the callee-saved registers are pushed first, so the
 * spill slots must live BELOW them.  They are addressed off %rbp with
 * offsets starting at -56 (the five pushes occupy -16 .. -48).
 */

    .text

/* ---------------- stack frame slots (relative to %rbp) ----------------
 *   -8  : saved %rbp area is at 0(%rbp); -8 is free but kept unused
 *   -16 : saved %rbx
 *   -24 : saved %r12
 *   -32 : saved %r13
 *   -40 : saved %r14
 *   -48 : saved %r15
 *   -56 and below : our data
 * --------------------------------------------------------------------- */
#define FR_N      -56       /* n                                         */
#define FR_NM1    -64       /* n-1 : exclusive bound of the i and j loops */
#define FR_A      -72       /* base pointer of A                         */
#define FR_B      -80       /* base pointer of B                         */
#define FR_T      -88       /* remaining time steps                      */
#define FR_KEND   -96       /* 8 + 8*((n-2) & ~3) : end of vector part   */

/* ----------------------------------------------------------------------
 * SWEEP -- one half step: dst = stencil(src)
 *
 *   sbase, dbase : frame slots holding the source / destination base
 *   tag          : unique suffix for local labels
 *
 * Registers held across the whole routine (never written by the macro):
 *   %r8  = 8*n          j stride in bytes
 *   %r9  = 8*n*n        i stride in bytes
 *   %r10 = (n-2) & ~3   doubles covered by full vectors
 *   %r11 = (n-2) & 3    leftover lanes (0..3)
 *   %ymm13 = 0.125, %ymm14 = 2.0, %ymm15 = tail mask
 *
 * Registers used by the macro:
 *   %r12 = i, %r13 = j, %rbx = byte offset of (i,j,0),
 *   %rax = &src[i][j][0], %rdx = &dst[i][j][0],
 *   %rsi = byte offset of the current k block, %rcx = scratch pointer,
 *   %ymm0-%ymm7 = stencil data.
 * ---------------------------------------------------------------------- */
    .macro  SWEEP sbase, dbase, tag

    movq    $1, %r12                     /* i = 1 */
.Li\tag:
    movq    %r12, %rbx
    imulq   %r9, %rbx                    /* i * 8*n*n */
    addq    %r8, %rbx                    /* + 8*n, since j starts at 1 */
    movq    $1, %r13                     /* j = 1 */

.Lj\tag:
    movq    \sbase(%rbp), %rax
    addq    %rbx, %rax                   /* &src[i][j][0] */
    movq    \dbase(%rbp), %rdx
    addq    %rbx, %rdx                   /* &dst[i][j][0] */

    movq    $8, %rsi                     /* k = 1 -> byte offset 8 */
    testq   %r10, %r10
    jz      .Ltail\tag

.Lk\tag:
    leaq    (%rax,%rsi), %rcx            /* &src[i][j][k] */

    vmovupd (%rcx), %ymm0                /* c      = src[i][j][k]   */
    vmulpd  %ymm14, %ymm0, %ymm1         /* 2*c                     */

    /* ---- i axis ---- */
    vmovupd (%rcx,%r9), %ymm2            /* src[i+1][j][k] */
    subq    %r9, %rcx
    vmovupd (%rcx), %ymm3                /* src[i-1][j][k] */
    addq    %r9, %rcx
    vsubpd  %ymm1, %ymm2, %ymm2          /* up - 2c */
    vaddpd  %ymm3, %ymm2, %ymm2          /* + down  */
    vmulpd  %ymm13, %ymm2, %ymm2         /* * 0.125 */

    /* ---- j axis ---- */
    vmovupd (%rcx,%r8), %ymm4            /* src[i][j+1][k] */
    subq    %r8, %rcx
    vmovupd (%rcx), %ymm5                /* src[i][j-1][k] */
    addq    %r8, %rcx
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm4, %ymm4

    /* ---- k axis (unit stride) ---- */
    vmovupd 8(%rcx), %ymm6               /* src[i][j][k+1] */
    vmovupd -8(%rcx), %ymm7              /* src[i][j][k-1] */
    vsubpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm6, %ymm6

    /* ((ti + tj) + tk) + c : same association as the C expression */
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2

    vmovupd %ymm2, (%rdx,%rsi)

    addq    $32, %rsi                    /* 4 doubles */
    cmpq    FR_KEND(%rbp), %rsi
    jb      .Lk\tag

.Ltail\tag:
    testq   %r11, %r11                   /* 0 leftover lanes? */
    jz      .Ljnext\tag

    leaq    (%rax,%rsi), %rcx

    vmovupd (%rcx), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1

    vmovupd (%rcx,%r9), %ymm2
    subq    %r9, %rcx
    vmovupd (%rcx), %ymm3
    addq    %r9, %rcx
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2

    vmovupd (%rcx,%r8), %ymm4
    subq    %r8, %rcx
    vmovupd (%rcx), %ymm5
    addq    %r8, %rcx
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm4, %ymm4

    vmovupd 8(%rcx), %ymm6
    vmovupd -8(%rcx), %ymm7
    vsubpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm6, %ymm6

    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2

    /* masked store: only the first %r11 lanes are written, so the
       k = n-1 boundary element stays untouched */
    vmaskmovpd %ymm2, %ymm15, (%rdx,%rsi)

.Ljnext\tag:
    addq    %r8, %rbx                    /* next j row */
    incq    %r13
    cmpq    FR_NM1(%rbp), %r13
    jb      .Lj\tag

    incq    %r12
    cmpq    FR_NM1(%rbp), %r12
    jb      .Li\tag
    .endm

/* ---------------------------------------------------------------------- */

    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                         /* -16(%rbp) */
    pushq   %r12                         /* -24(%rbp) */
    pushq   %r13                         /* -32(%rbp) */
    pushq   %r14                         /* -40(%rbp) */
    pushq   %r15                         /* -48(%rbp) */
    subq    $64, %rsp                    /* data slots -56 .. -112       */

    cmpq    $3, %rsi                     /* n < 3 : no interior points */
    jl      .Lexit
    testq   %rdi, %rdi
    jle     .Lexit

    movq    %rsi, FR_N(%rbp)
    leaq    -1(%rsi), %rax
    movq    %rax, FR_NM1(%rbp)
    movq    %rdx, FR_A(%rbp)
    movq    %rcx, FR_B(%rbp)
    movq    %rdi, FR_T(%rbp)

    /* strides */
    movq    %rsi, %r8
    shlq    $3, %r8                      /* 8*n     */
    movq    %r8, %r9
    imulq   %rsi, %r9                    /* 8*n*n   */

    /* split the interior row length n-2 into vectors + remainder */
    leaq    -2(%rsi), %rax               /* n-2 */
    movq    %rax, %r11
    andq    $3, %r11                     /* leftover lanes, 0..3 */
    andq    $-4, %rax
    movq    %rax, %r10                   /* doubles in full vectors */

    /* end byte offset of the vector part: 8 + 8*r10 */
    leaq    8(,%r10,8), %rax
    movq    %rax, FR_KEND(%rbp)

    /* constants */
    vbroadcastsd .LCeighth(%rip), %ymm13
    vbroadcastsd .LCtwo(%rip), %ymm14

    /* tail mask enabling the first %r11 lanes */
    leaq    .LCmask(%rip), %rax
    movq    %r11, %rcx
    shlq    $5, %rcx                     /* 32 bytes per table entry */
    vmovupd (%rax,%rcx), %ymm15

.Ltime:
    SWEEP   FR_A, FR_B, _ab              /* B = stencil(A) */
    SWEEP   FR_B, FR_A, _ba              /* A = stencil(B) */

    decq    FR_T(%rbp)
    jnz     .Ltime

.Lexit:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d

/* ---------------------------------------------------------------------- */
    .section .rodata
    .align  32
.LCeighth:
    .double 0.125
.LCtwo:
    .double 2.0

    /* mask table: entry r enables exactly the first r lanes */
    .align  32
.LCmask:
    .quad   0,  0,  0, 0                 /* r = 0 */
    .quad   -1, 0,  0, 0                 /* r = 1 */
    .quad   -1, -1, 0, 0                 /* r = 2 */
    .quad   -1, -1, -1, 0                /* r = 3 */

    .section .note.GNU-stack,"",@progbits
