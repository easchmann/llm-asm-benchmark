/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * n x n matrices, row-major (element (i,j) at index i*n + j).
 * Two sweeps per time step:
 *   B[1..n-2][1..n-2] = 0.2 * 5-point stencil of A
 *   A[1..n-2][1..n-2] = 0.2 * 5-point stencil of B
 * Border rows/columns are never written.
 *
 * GNU as, AT&T syntax, x86-64 System V, SSE2/AVX/AVX2 only.
 */

/* Macro: one complete sweep, src -> dst (giant macro, no calls allowed).
 * Arguments are the base pointer registers of the source / destination
 * arrays.  Numeric local labels are used so the macro can be expanded more
 * than once.
 *
 * Register map inside the sweep:
 *   %r15 = stride in bytes (8n)            constant
 *   %r10 = vec_end_off  = 8n-40            constant
 *   %rsi = end_off      = 8n-16            constant
 *   %r8  = rows remaining (n-2)
 *   %rax = source row i   pointer
 *   %rdx = dest   row i   pointer
 *   %r9  = source row i-1 pointer
 *   %r11 = source row i+1 pointer
 *   %rcx = byte offset of column j inside a row
 *   %ymm6 = broadcast of 0.2  (low lane used as scalar 0.2 in the tail)
 */
    .macro  sweep src, dst
    movq    \src, %rax
    movq    \dst, %rdx
    addq    %r15, %rax              /* row i = 1 */
    addq    %r15, %rdx
    movq    %r14, %r8
    subq    $2, %r8                 /* nrow = n-2 */
    testq   %r8, %r8
    jle     7f                      /* no interior rows */

1:  /* -------- row loop (i = 1 .. n-2) -------- */
    movq    %rax, %r9
    subq    %r15, %r9               /* row i-1 */
    leaq    (%rax,%r15), %r11       /* row i+1 */
    movq    $8, %rcx                /* off of column j = 1 */

    cmpq    %r10, %rcx              /* signed: skip vector part if none */
    jg      3f

4:  /* -------- vector part: 4 doubles / block, j = 4k+1 --------- */
    vmovupd (%rax,%rcx), %ymm5              /* centre */
    vaddpd  -8(%rax,%rcx), %ymm5, %ymm5     /* + left  */
    vaddpd   8(%rax,%rcx), %ymm5, %ymm5     /* + right */
    vaddpd  (%r11,%rcx), %ymm5, %ymm5       /* + i+1   */
    vaddpd  (%r9,%rcx), %ymm5, %ymm5        /* + i-1   */
    vmulpd  %ymm6, %ymm5, %ymm5             /* * 0.2   */
    vmovupd %ymm5, (%rdx,%rcx)
    addq    $32, %rcx
    cmpq    %r10, %rcx
    jle     4b

3:  /* -------- scalar tail: remaining (n-2) % 4 columns -------- */
    cmpq    %rsi, %rcx
    jg      6f

5:
    vmovsd  (%rax,%rcx), %xmm5
    vaddsd  -8(%rax,%rcx), %xmm5, %xmm5
    vaddsd   8(%rax,%rcx), %xmm5, %xmm5
    vaddsd  (%r11,%rcx), %xmm5, %xmm5
    vaddsd  (%r9,%rcx), %xmm5, %xmm5
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx)
    addq    $8, %rcx
    cmpq    %rsi, %rcx
    jle     5b

6:  /* -------- next row -------- */
    addq    %r15, %rax
    addq    %r15, %rdx
    decq    %r8
    jnz     1b
7:
    .endm


    .text
    .p2align 4,,15
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12              /* A */
    movq    %rcx, %r13              /* B */
    movq    %rsi, %r14              /* n */

    movq    %rsi, %r15
    shlq    $3, %r15                /* stride = 8n bytes        */
    leaq    -40(%r15), %r10         /* vec_end_off = 8n - 40    */
    leaq    -16(%r15), %rsi         /* end_off     = 8n - 16    */

    vbroadcastsd .LC0(%rip), %ymm6  /* 0.2 broadcast            */

    testq   %rdi, %rdi              /* tsteps <= 0: nothing to do */
    jle     .Ldone

.Ltstep:
    sweep   %r12, %r13              /* B := Jacobi(A) */
    sweep   %r13, %r12              /* A := Jacobi(B) */
    decq    %rdi
    jnz     .Ltstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   jacobi2d, .-jacobi2d


    .section .rodata
    .p2align 3
.LC0:
    .quad   0x3fc999999999999a      /* IEEE double for 0.2 */

    .section .note.GNU-stack,"",@progbits
