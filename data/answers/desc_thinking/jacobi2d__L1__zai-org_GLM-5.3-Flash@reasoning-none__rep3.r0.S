/*
 * jacobi2d.S -- 5-point Jacobi stencil kernel (double precision).
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  tsteps = %rdi,  n = %rsi,  A = %rdx,  B = %rcx
 *
 * Row-major layout, element (i,j) at index i*n + j.  For 1 <= i,j <= n-2
 * every time step computes:
 *
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * The border rows/columns of both matrices are read but never written.
 * Only AVX (VEX, 256-bit) instructions are used, all loads/stores in
 * their unaligned form, so any runtime n >= 3 is supported.
 * No calls, no AVX-512.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/*
 * STENCIL_PASS SRC, DST
 *
 * DST[i][j] <- 0.2*(SRC[i][j] + SRC[i][j-1] + SRC[i][j+1]
 *                  + SRC[i+1][j] + SRC[i-1][j])   for all interior (i,j).
 *
 * Entry state:  \SRC, \DST - base pointers of source / destination matrix
 *               %rbx - row stride in bytes (= n*8)
 *               %ymm15 - 0.2 broadcast to all lanes
 * Clobbers:     %rax %rcx %rsi %r8 %r9 %r10 %r11 %ymm0-%ymm4
 */
    .macro  STENCIL_PASS SRC, DST
    /* Column pointers for row i = 1, column j = 1 (first interior element). */
    lea     8(\SRC,%rbx), %rax       /* &SRC[1][1]   (center row)   */
    lea     (%rax,%rbx), %r8         /* &SRC[2][1]   (row above)    */
    lea     8(\SRC), %r9             /* &SRC[0][1]   (row below)    */
    lea     8(\DST,%rbx), %r10       /* &DST[1][1]                  */

    /* Number of interior rows. */
    mov     %rbx, %rsi
    shr     $3, %rsi                 /* n                            */
    sub     $2, %rsi                 /* n - 2   (>= 1 for n >= 3)    */
    jle     .Lpass_end\@             /* defensive: no interior rows  */

.Lrow_loop\@:
    /* Loop bounds for this row: first not-processed column address.
       (At the row start %rax == &SRC[i][1].) */
    lea     -40(%rax,%rbx), %r11     /* vector part ends before &SRC[i][n-4] */
    lea     -16(%rax,%rbx), %rcx     /* whole part  ends before &SRC[i][n-1] */

    /* Vector part: 4 columns per iteration, chunks starting at columns
       j = 1, 5, 9, ... while j + 3 is still interior (j <= n-5). */
    cmp     %r11, %rax
    jae     .Lscal_check\@
.Lvec_loop\@:
    vmovupd -8(%rax), %ymm0          /* SRC[i][j-1 .. j+2]  (left)    */
    vmovupd (%rax),   %ymm2          /* SRC[i][j   .. j+3]  (center)  */
    vmovupd 8(%rax),  %ymm3          /* SRC[i][j+1 .. j+4]  (right)   */
    vmovupd (%r8),    %ymm4          /* SRC[i+1][j .. j+3]            */
    vmovupd (%r9),    %ymm1          /* SRC[i-1][j .. j+3]            */
    vaddpd  %ymm2, %ymm0, %ymm0      /* center + left                 */
    vaddpd  %ymm3, %ymm0, %ymm0      /* + right                       */
    vaddpd  %ymm4, %ymm0, %ymm0      /* + above                       */
    vaddpd  %ymm1, %ymm0, %ymm0      /* + below                       */
    vmulpd  %ymm15, %ymm0, %ymm0     /* * 0.2                         */
    vmovupd %ymm0, (%r10)
    add     $32, %rax
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    cmp     %r11, %rax
    jb      .Lvec_loop\@

.Lscal_check\@:
    /* Scalar part: remaining 0..3 interior columns of this row,
       i.e. columns j with &SRC[i][j] < &SRC[i][n-1]. */
    cmp     %rcx, %rax
    jae     .Lrow_done\@
.Lscal_loop\@:
    vmovsd  -8(%rax), %xmm0          /* SRC[i][j-1]                   */
    vmovsd  (%rax),   %xmm2          /* SRC[i][j]                     */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  8(%rax),  %xmm2          /* SRC[i][j+1]                   */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r8),    %xmm2          /* SRC[i+1][j]                   */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r9),    %xmm2          /* SRC[i-1][j]                   */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0     /* * 0.2                         */
    vmovsd  %xmm0, (%r10)
    add     $8, %rax
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    cmp     %rcx, %rax
    jb      .Lscal_loop\@

.Lrow_done\@:
    /* All four pointers now sit at column n-1 of their respective rows;
       the same column of the next row lies another 16 bytes ahead. */
    add     $16, %rax
    add     $16, %r8
    add     $16, %r9
    add     $16, %r10
    dec     %rsi
    jnz     .Lrow_loop\@
.Lpass_end\@:
    .endm

    .p2align 4
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r14          /* tsteps                              */
    mov     %rsi, %rbx
    shl     $3, %rbx            /* %rbx = n*8 (row stride in bytes)    */
    mov     %rdx, %r12          /* A                                   */
    mov     %rcx, %r13          /* B                                   */
    vbroadcastsd .Lconst02(%rip), %ymm15

    test    %r14, %r14
    je      .Ldone
.Ltime_step:
    STENCIL_PASS %r12, %r13    /* B[i][j] <- f(A)                     */
    STENCIL_PASS %r13, %r12    /* A[i][j] <- f(B)                     */
    dec     %r14
    jnz     .Ltime_step

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align  8
.Lconst02:
    .double 0.2
