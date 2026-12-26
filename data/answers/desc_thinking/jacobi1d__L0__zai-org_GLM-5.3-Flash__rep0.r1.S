/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
 *
 * Computes, for inner elements i = 1 .. n-2:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0     (reads A, writes B)
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0     (reads B, writes A)
 * per time step.  A[0], A[n-1], B[0], B[n-1] keep their incoming values.
 *
 * The output index (i) starts at element 1, so stores go at byte
 * offset 8 while the shifted input loads (starting at i-1) go at
 * byte offset 0 — hence the +8 on every store.
 */

    .section .rodata
    .balign 32
.Lconst3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
    .balign 16
jacobi1d:
    push %r12
    push %r13

    /* constants: ymm4 = {3,3,3,3}, xmm6 = {3,3}, xmm5 = 3.0 */
    vmovupd .Lconst3(%rip), %ymm4
    movupd  .Lconst3(%rip), %xmm6
    movsd   .Lconst3(%rip), %xmm5

.Ltime:
    /* inner count m = n - 2 (elements 1 .. n-2) */
    mov %rsi, %rax
    sub $2, %rax

    /* ---------- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */

    mov  %rax, %r13
    shr  $2, %r13              /* number of 4-wide (AVX2) vectors */
    xor  %r12d, %r12d          /* %r12 = byte offset; iteration j handles
                                  i = 4j+1 .. 4j+4 : loads at A + 32j,
                                  stores at B + 32j + 8            */
.Lv1:
    test %r13, %r13
    je   .Ls1
    vmovupd (%rdx,%r12),   %ymm0          /* A[i-1 .. i+2] */
    vmovupd 8(%rdx,%r12),  %ymm1          /* A[i   .. i+3] */
    vmovupd 16(%rdx,%r12), %ymm2          /* A[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r12)           /* B[i .. i+3]   */
    add  $32, %r12
    dec  %r13
    jnz  .Lv1

.Ls1:
    /* remainder of 0..3 elements: one 2-wide step, then scalar */
    mov  %rax, %r13
    and  $3, %r13
    cmp  $2, %r13
    jb   .Ls1a
    movupd (%rdx,%r12),   %xmm0
    movupd 8(%rdx,%r12),  %xmm1
    movupd 16(%rdx,%r12), %xmm2
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    divpd %xmm6, %xmm0
    movupd %xmm0, 8(%rcx,%r12)
    add  $16, %r12
    sub  $2, %r13
.Ls1a:
    test %r13, %r13
    je   .Ldone1
    movsd (%rdx,%r12),   %xmm0
    addsd 8(%rdx,%r12),  %xmm0
    addsd 16(%rdx,%r12), %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 8(%rcx,%r12)
.Ldone1:

    /* ---------- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */

    mov  %rax, %r13
    shr  $2, %r13
    xor  %r12d, %r12d
.Lv2:
    test %r13, %r13
    je   .Ls2
    vmovupd (%rcx,%r12),   %ymm0          /* B[i-1 .. i+2] */
    vmovupd 8(%rcx,%r12),  %ymm1          /* B[i   .. i+3] */
    vmovupd 16(%rcx,%r12), %ymm2          /* B[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r12)           /* A[i .. i+3]   */
    add  $32, %r12
    dec  %r13
    jnz  .Lv2

.Ls2:
    mov  %rax, %r13
    and  $3, %r13
    cmp  $2, %r13
    jb   .Ls2a
    movupd (%rcx,%r12),   %xmm0
    movupd 8(%rcx,%r12),  %xmm1
    movupd 16(%rcx,%r12), %xmm2
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    divpd %xmm6, %xmm0
    movupd %xmm0, 8(%rdx,%r12)
    add  $16, %r12
    sub  $2, %r13
.Ls2a:
    test %r13, %r13
    je   .Ldone2
    movsd (%rcx,%r12),   %xmm0
    addsd 8(%rcx,%r12),  %xmm0
    addsd 16(%rcx,%r12), %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 8(%rdx,%r12)
.Ldone2:

    dec %rdi
    jnz .Ltime

    vzeroupper
    pop %r13
    pop %r12
    ret
    .size jacobi1d, .-jacobi1d
