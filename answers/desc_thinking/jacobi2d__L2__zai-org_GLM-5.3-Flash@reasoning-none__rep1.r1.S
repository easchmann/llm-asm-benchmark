/*
 * jacobi2d.S — 5-point Jacobi stencil for the PolyBench-style kernel:
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * For each time step:
 *   1) B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   2) A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for all interior 1 <= i,j <= n-2; border rows/columns are never written.
 *
 * Element (i, j) is at index i*n + j (row-major, 8 bytes per double).
 * A pointer P and a column byte offset o*8 address element (row, col) as
 * P + (row*n + col)*8.
 *
 * GNU as, AT&T syntax, System V AMD64 ABI, Linux.
 * Uses only AVX VEX-encoded instructions (no AVX-512, no calls).
 *
 * The floating-point additions are performed in exactly the reference
 * order (center, left, right, (i+1), (i-1), then multiply by 0.2), both
 * in the vectorized and the scalar remainder path.
 *
 * IMPORTANT FIX: the broadcast of the 0.2 constant uses VBCASTSD-style
 * VBROADCASTSD, which loads exactly 8 bytes. (VMOVDDUP with a %ymm
 * destination is the 256-bit form and reads 32 bytes of memory, which
 * pulled garbage into lanes 2/3 of the multiplier register.)
 *
 * Register map:
 *   %rbx  = A base          %r12 = B base
 *   %r13  = row stride in bytes (n*8)   %r14 = m = n-2 (interior size)
 *   %rdi  = remaining time steps
 *   Per sweep: %r8 = source row i-1, %r15 = source row i,
 *              %r9 = source row i+1, %rbp = destination row i,
 *              %r10 = column byte offset, %r11 = loop counters,
 *              %rax = remaining rows
 *   %ymm15 / %xmm15 = broadcast constant 0.2
 */

    .text
    .p2align 4

/*
 * SWEEP sbase, dbase, tag
 *
 * One complete sweep over the interior:
 *   dbase[i][j] = 0.2 * (sbase[i][j] + sbase[i][j-1] + sbase[i][j+1]
 *                        + sbase[i+1][j] + sbase[i-1][j])
 * for 1 <= i,j <= n-2, using %ymm15 = 0.2 (all lanes) and this register
 * map (uses %r8, %r9, %r10, %r15, %rbp, %r11, %rax, %ymm0, %ymm1 only;
 * relies on %r13 = row stride, %r14 = m being set up by the caller).
 */
.macro SWEEP sbase, dbase, tag
    movq    \sbase, %r8                    /* source row 0 (i-1)          */
    leaq    (\sbase, %r13), %r15           /* source row 1 (i)            */
    leaq    (\sbase, %r13, 2), %r9         /* source row 2 (i+1)          */
    leaq    (\dbase, %r13), %rbp           /* destination row 1           */
    movq    %r14, %rax                     /* rows to process = m         */
.Lrow\tag:
    movq    %r14, %r11
    shrq    $2, %r11                       /* number of full 4-wide vectors */
    movl    $8, %r10d                      /* byte offset of interior col 1 */
    testq   %r11, %r11
    jz      .Lrem\tag
.Lvec\tag:
    vmovupd (%r15, %r10), %ymm0            /* S[i][j .. j+3]              */
    vmovupd -8(%r15, %r10), %ymm1          /* S[i][j-1 .. j+2]            */
    vaddpd  %ymm1, %ymm0, %ymm0            /* + S[i][j-1]                 */
    vmovupd 8(%r15, %r10), %ymm1           /* S[i][j+1 .. j+4]            */
    vaddpd  %ymm1, %ymm0, %ymm0            /* + S[i][j+1]                 */
    vmovupd (%r9, %r10), %ymm1             /* S[i+1][j .. j+3]            */
    vaddpd  %ymm1, %ymm0, %ymm0            /* + S[i+1][j]                 */
    vmovupd (%r8, %r10), %ymm1             /* S[i-1][j .. j+3]            */
    vaddpd  %ymm1, %ymm0, %ymm0            /* + S[i-1][j]                 */
    vmulpd  %ymm15, %ymm0, %ymm0           /* * 0.2                       */
    vmovupd %ymm0, (%rbp, %r10)            /* D[i][j .. j+3]              */
    addq    $32, %r10
    decq    %r11
    jnz     .Lvec\tag
.Lrem\tag:
    movq    %r14, %r11
    andq    $3, %r11                       /* leftover columns (m & 3)    */
    jz      .Lrowend\tag
.Lsca\tag:
    vmovsd  (%r15, %r10), %xmm0            /* S[i][j]                     */
    vaddsd  -8(%r15, %r10), %xmm0, %xmm0   /* + S[i][j-1]                 */
    vaddsd  8(%r15, %r10), %xmm0, %xmm0    /* + S[i][j+1]                 */
    vaddsd  (%r9, %r10), %xmm0, %xmm0      /* + S[i+1][j]                 */
    vaddsd  (%r8, %r10), %xmm0, %xmm0      /* + S[i-1][j]                 */
    vmulsd  %xmm15, %xmm0, %xmm0           /* * 0.2                       */
    vmovsd  %xmm0, (%rbp, %r10)            /* D[i][j]                     */
    addq    $8, %r10
    decq    %r11
    jnz     .Lsca\tag
.Lrowend\tag:
    addq    %r13, %r8                      /* advance all row pointers    */
    addq    %r13, %r15
    addq    %r13, %r9
    addq    %r13, %rbp
    decq    %rax
    jnz     .Lrow\tag
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4
jacobi2d:
    endbr64
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    movq    %rdx, %rbx                     /* A                           */
    movq    %rcx, %r12                     /* B                           */
    movq    %rsi, %r13
    shlq    $3, %r13                       /* row stride in bytes = n*8   */
    leaq    -2(%rsi), %r14                 /* m = n - 2                   */
    testq   %r14, %r14
    jle     .Ldone                         /* (defensive) no interior     */
    testq   %rdi, %rdi
    jle     .Ldone                         /* (defensive) no time steps   */

    /* All four lanes = 0.2. VBROADCASTSD (AVX) reads exactly 8 bytes,
     * unlike VMOVDDUP %ymm,mem which reads 32 bytes.                    */
    vbroadcastsd .Lcoef(%rip), %ymm15

.Lstep:
    SWEEP   %rbx, %r12, 1                  /* B[i][j] = 0.2 * (... A ...) */
    SWEEP   %r12, %rbx, 2                  /* A[i][j] = 0.2 * (... B ...) */
    decq    %rdi
    jnz     .Lstep

    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.Lcoef:
    .double 0.2
