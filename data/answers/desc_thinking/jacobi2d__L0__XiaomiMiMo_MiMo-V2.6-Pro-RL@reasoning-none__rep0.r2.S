    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 * SysV ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

jacobi2d:
    /*
     * Use the same register setup for both sweeps. Instead of duplicating
     * code, we iterate t = 2*tsteps "half steps", and swap A/B each half step.
     * But it's easier to just duplicate two small inner loops; do that here
     * with a shared "one sweep" body via a macro-free approach: we branch back
     * once (mirrored by swapping src/dst pointers in a register).
     */

    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    /* callee-saved usage:
     *  r12 = tsteps
     *  r13 = n
     *  r14 = A
     *  r15 = B
     *  rbx = t (loop counter)
     */
    movq   %rdi, %r12
    movq   %rsi, %r13
    movq   %rdx, %r14
    movq   %rcx, %r15

    vzeroupper

    /* Load 0.2 broadcast */
    movsd  .Lfpoint2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    /* Outer time loop */
    xorq   %rbx, %rbx
.Ltime_loop:
    cmpq   %r12, %rbx
    jae    .Ldone

    /* ========== Sweep 1: A -> B ========== */
    /* For each i in [1, n-2), rsi = i (int) */
    movq   $1, %rsi
.Lsweep1_i:
    movq   %r13, %rax
    subq   $1, %rax            /* rax = n-1 */
    cmpq   %rax, %rsi
    jae    .Lsweep1_i_done

    /* r8 = i*n (row offset) */
    movq   %rsi, %r8
    imulq  %r13, %r8

    /* r9 = (i-1)*n, r10 = (i+1)*n */
    movq   %r8, %r9
    subq   %r13, %r9
    movq   %r8, %r10
    addq   %r13, %r10

    /* r11 = rowstride bytes = 8*n (only used for a load offset; can use scaled index but j index is row-relative) */

    /* Inner j: [1, n-2) */
    movq   $1, %rdx            /* j */
.Lsweep1_j:
    movq   %r13, %rcx
    subq   $2, %rcx            /* rcx = n-2 */
    cmpq   %rcx, %rdx
    jae    .Lsweep1_j_done

    /* Compute A + (i*n + j)*8 addresses via 64-bit arithmetic */
    /* addr = A + (r8 + j)*8 */
    leaq   (%r8, %rdx), %rdi
    leaq   (%r9, %rdx), %rbp
    leaq   (%r10, %rdx), %r11

    /* idx1 = rdi-1 (j-1), idx2 = rdi+1 (j+1) */

    /* Load 5 values */
    movsd  (%r14, %rdi, 8), %xmm1       /* A[i][j] */
    movsd  (%r14, %rdi, 8), %xmm2
    /* Let's do it more directly with direct addressing */

    /* reset: do all loads with proper offsets */
    /* center: A[i*n+j]  ->  A + (r8 + j)*8         */
    /* left:   A[i*n+j-1] -> A + (r8 + j - 1)*8     */
    /* right:  A[i*n+j+1] -> A + (r8 + j + 1)*8     */
    /* down:   A[(i+1)*n + j] -> A + (r10 + j)*8    */
    /* up:     A[(i-1)*n + j] -> A + (r9 + j)*8     */

    leaq   (%r8, %rdx, 1), %rdi        /* center offset in elements */
    /* rdi = r8 + j */

    movsd  (%r14, %rdi, 8), %xmm1       /* center */
    movsd  -8(%r14, %rdi, 8), %xmm2     /* left   */
    movsd  8(%r14, %rdi, 8), %xmm3      /* right  */
    /* rbp = r9 + j = up offset */
    leaq   (%r9, %rdx), %rbp
    movsd  (%r14, %rbp, 8), %xmm4       /* up     */
    /* r11 = r10 + j = down offset */
    leaq   (%r10, %rdx), %r11
    movsd  (%r14, %r11, 8), %xmm5       /* down   */

    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    mulsd  %xmm15, %xmm1

    movsd  %xmm1, (%r15, %rdi, 8)       /* B[i*n+j] = value */

    addq   $1, %rdx
    jmp    .Lsweep1_j
.Lsweep1_j_done:

    addq   $1, %rsi
    jmp    .Lsweep1_i
.Lsweep1_i_done:

    /* ========== Sweep 2: B -> A ========== */
    movq   $1, %rsi
.Lsweep2_i:
    movq   %r13, %rax
    subq   $1, %rax
    cmpq   %rax, %rsi
    jae    .Lsweep2_i_done

    movq   %rsi, %r8
    imulq  %r13, %r8
    movq   %r8, %r9
    subq   %r13, %r9
    movq   %r8, %r10
    addq   %r13, %r10

    movq   $1, %rdx
.Lsweep2_j:
    movq   %r13, %rcx
    subq   $2, %rcx
    cmpq   %rcx, %rdx
    jae    .Lsweep2_j_done

    leaq   (%r8, %rdx), %rdi

    movsd  (%r15, %rdi, 8), %xmm1
    movsd  -8(%r15, %rdi, 8), %xmm2
    movsd  8(%r15, %rdi, 8), %xmm3
    leaq   (%r9, %rdx), %rbp
    movsd  (%r15, %rbp, 8), %xmm4
    leaq   (%r10, %rdx), %r11
    movsd  (%r15, %r11, 8), %xmm5

    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    mulsd  %xmm15, %xmm1

    movsd  %xmm1, (%r14, %rdi, 8)

    addq   $1, %rdx
    jmp    .Lsweep2_j
.Lsweep2_j_done:

    addq   $1, %rsi
    jmp    .Lsweep2_i
.Lsweep2_i_done:

    addq   $1, %rbx
    jmp    .Ltime_loop
.Ldone:

    vzeroupper

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lfpoint2:
    .quad 0x3fc999999999999a   /* 0.2 as double */
