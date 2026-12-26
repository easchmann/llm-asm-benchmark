/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3D heat equation. tsteps iterations; each iteration:
 *   Phase 1: B[i][j][k] = A[i][j][k] + 0.125*(
 *                 A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k] +
 *                 A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k] +
 *                 A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
 *             )
 *           for 1 <= i,j,k <= n-2.
 *   Phase 2: same from B into A.
 *
 * Simplifies to: dst = -1.75*center + 0.125*(sum of 6 neighbors)
 *
 * x86-64 Linux, System V ABI, GNU AT&T syntax.
 */

    .globl heat3d
    .type  heat3d, @function

    /* Vector constants: 0.125 and -1.75 replicated across 4 lanes (ymm) */
    .p2align 4
    .local c_0125
c_0125:
    .quad 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000

    .p2align 4
    .local c_neg175
c_neg175:
    .quad 0xC006000000000000, 0xC006000000000000, 0xC006000000000000, 0xC006000000000000

heat3d:
    /*
     * rdi = tsteps, rsi = n, rdx = A, rcx = B
     *
     * Strategy:
     *   Outer loop: tsteps iterations.
     *   Each iteration: phase 1 (A->B), phase 2 (B->A).
     *   For each phase: triple nested loop i=1..n-2, j=1..n-2, k=1..n-2.
     *   Inner k-loop uses AVX 256-bit (4 doubles at a time).
     *
     * Register plan:
     *   r15 = tsteps (loop counter)
     *   r12 = n
     *   r11 = n-2
     *   r13 = A base
     *   r14 = B base
     *   r8  = n*8 (stride for j, in bytes)
     *   r7  = n*n*8 (stride for i, in bytes)
     *   r10 = src base (set per phase)
     *   r9  = dst base (set per phase)
     *   rax = i counter
     *   rbx = j counter
     *   rcx = k offset (0-based, starts at 8 for k=1)
     *   rdx = temp
     *   rsi = src row base for current (i,j)
     *   rdi = dst row base for current (i,j)
     *   xmm0 = 0.125 scalar, xmm1 = -1.75 scalar
     */

    push   %rbp
    mov    %rsp, %rbp
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %r11
    push   %r10
    push   %r9
    push   %r8
    push   %rbx
    push   %rax

    /* Save parameters */
    mov    %rdi, %r15         /* r15 = tsteps */
    mov    %rsi, %r12         /* r12 = n */
    mov    %rdx, %r13         /* r13 = A */
    mov    %rcx, %r14         /* r14 = B */

    /* Compute strides */
    mov    %r12, %rax
    imul   $8, %rax           /* rax = n*8 */
    mov    %rax, %r8          /* r8 = n*8 */

    mov    %r12, %rax
    imul   %r12, %rax         /* rax = n*n */
    imul   $8, %rax           /* rax = n*n*8 */
    mov    %rax, %r7          /* r7 = n*n*8 */

    /* n-2 */
    mov    %r12, %r11
    sub    $2, %r11           /* r11 = n-2 */

    /* Load scalar constants into xmm (we'll broadcast to ymm as needed) */
    vmovsd c_0125(%rip), %xmm0
    vmovsd c_neg175(%rip), %xmm1

    /* tsteps loop */
.Ltsteps:
    test   %r15, %r15
    je     .Ldone

    /* ---- Phase 1: src = A (r13), dst = B (r14) ---- */
    mov    %r13, %r10         /* r10 = src base = A */
    mov    %r14, %r9          /* r9  = dst base = B */

    mov    $1, %rax           /* i = 1 */
.Li_loop1:
    /* rax = i, from 1 to n-2 */
    /* Compute off_i = i * n*n*8 */
    mov    %rax, %rdx
    imul   %r7, %rdx         /* rdx = off_i */

    mov    $1, %rbx           /* j = 1 */
.Lj_loop1:
    /* rbx = j, from 1 to n-2 */
    /* Compute off_j = j * n*8 */
    mov    %rbx, %rcx
    imul   %r8, %rcx         /* rcx = off_j */

    /* src row base = r10 + off_i + off_j */
    lea    (%r10,%rdx), %rsi /* rsi = r10 + off_i */
    add    %rcx, %rsi        /* rsi = src row base for (i,j,0) */

    /* dst row base = r9 + off_i + off_j */
    lea    (%r9,%rdx), %rdi  /* rdi = r9 + off_i */
    add    %rcx, %rdi        /* rdi = dst row base for (i,j,0) */

    /* k loop: process k=1,2,...,n-2 in groups of 4.
     * Start at offset 8 (k=1). Process 4 at a time.
     * Last full group starts at k = 1, 5, 9, ...
     * We need k from 1 to n-2.
     * n-2 interior points in k dimension.
     * Process in chunks of 4: floor((n-2)/4) full chunks + remainder.
     *
     * Let me use a counter: number of elements to process = n-2.
     * Process 4 at a time while >= 4 remain, then handle remainder.
     *
     * Actually, let's just loop with a counter for the number of
     * elements remaining, processing 4 at a time.
     */

    mov    %r11, %rcx         /* rcx = n-2 = number of interior k points */
    shl    $3, %rcx           /* rcx = (n-2)*8 = byte offset to end of interior k range */
                               /* Wait, I need to be more careful. */
    /* Let me use: offset from row start, starting at 8 (k=1).
     * We process elements at offsets 8, 16, 24, ..., 8*(n-2).
     * In groups of 4: offsets 8,16,24,32 (k=1,2,3,4), then 40,48,56,64 (k=5,6,7,8), etc.
     * So group_start_offset = 8 + 32*g for g=0,1,2,...
     * Number of groups = ceil((n-2)/4).
     *
     * Let me compute: remaining = n-2.
     * While remaining >= 4: process 4, remaining -= 4.
     * If remaining > 0: process remaining (1-3 elements) with scalar or masked.
     *
     * For simplicity and correctness, let me just do scalar processing
     * for each k. The vectorization adds complexity. Let me do scalar
     * for clarity and correctness.
     */

    /* Scalar k loop: k from 1 to n-2 */
    mov    $1, %rcx           /* rcx = k, 1 to n-2 */
.Lk_loop1:
    /* k = rcx */
    /* src address for (i,j,k) = rsi + k*8 */
    lea    (%rsi,%rcx,8), %rdx  /* rdx = &src[i][j][k] */

    /* Load 7 doubles */
    vmovsd (%rdx), %xmm2           /* center = src[i][j][k] */
    vmovsd (%r7)(%rdx), %xmm3     /* src[i+1][j][k] */
    vmovsd -(%r7)(%rdx), %xmm4    /* src[i-1][j][k] */
    vmovsd (%r8)(%rdx), %xmm5     /* src[i][j+1][k] */
    vmovsd -(%r8)(%rdx), %xmm6    /* src[i][j-1][k] */
    vmovsd 8(%rdx), %xmm7         /* src[i][j][k+1] */
    vmovsd -8(%rdx), %xmm8        /* src[i][j][k-1] */

    /* sum = xmm3 + xmm4 + xmm5 + xmm6 + xmm7 + xmm8 */
    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm7, %xmm8, %xmm11
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm9, %xmm11, %xmm9   /* xmm9 = sum of 6 neighbors */

    /* result = 0.125 * xmm9 + (-1.75) * xmm2 */
    vmulsd %xmm0, %xmm9, %xmm9   /* xmm9 = 0.125 * sum */
    vmulsd %xmm1, %xmm2, %xmm2   /* xmm2 = -1.75 * center */
    vaddsd %xmm2, %xmm9, %xmm2   /* xmm2 = result */

    /* Store to dst[i][j][k] = rdi + k*8 */
    lea    (%rdi,%rcx,8), %rdx
    vmovsd %xmm2, (%rdx)

    inc    %rcx
    cmp    %r11, %rcx            /* compare k with n-2 */
    jle    .Lk_loop1

    /* End of k loop for phase 1 */
    /* Increment j */
    inc    %rbx
    cmp    %r11, %rbx
    jle    .Lj_loop1

    /* Increment i */
    inc    %rax
    cmp    %r11, %rax
    jle    .Li_loop1

    /* ---- Phase 2: src = B (r14), dst = A (r13) ---- */
    mov    %r14, %r10         /* r10 = src base = B */
    mov    %r13, %r9          /* r9  = dst base = A */

    mov    $1, %rax           /* i = 1 */
.Li_loop2:
    /* rax = i, from 1 to n-2 */
    mov    %rax, %rdx
    imul   %r7, %rdx         /* rdx = off_i */

    mov    $1, %rbx           /* j = 1 */
.Lj_loop2:
    /* rbx = j, from 1 to n-2 */
    mov    %rbx, %rcx
    imul   %r8, %rcx         /* rcx = off_j */

    lea    (%r10,%rdx), %rsi /* rsi = src row base for (i,j,0) */
    add    %rcx, %rsi

    lea    (%r9,%rdx), %rdi  /* rdi = dst row base for (i,j,0) */
    add    %rcx, %rdi

    mov    $1, %rcx           /* k = 1 */
.Lk_loop2:
    lea    (%rsi,%rcx,8), %rdx
    vmovsd (%rdx), %xmm2
    vmovsd (%r7)(%rdx), %xmm3
    vmovsd -(%r7)(%rdx), %xmm4
    vmovsd (%r8)(%rdx), %xmm5
    vmovsd -(%r8)(%rdx), %xmm6
    vmovsd 8(%rdx), %xmm7
    vmovsd -8(%rdx), %xmm8

    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm7, %xmm8, %xmm11
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm9, %xmm11, %xmm9

    vmulsd %xmm0, %xmm9, %xmm9
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm9, %xmm2

    lea    (%rdi,%rcx,8), %rdx
    vmovsd %xmm2, (%rdx)

    inc    %rcx
    cmp    %r11, %rcx
    jle    .Lk_loop2

    inc    %rbx
    cmp    %r11, %rbx
    jle    .Lj_loop2

    inc    %rax
    cmp    %r11, %rax
    jle    .Li_loop2

    /* Decrement tsteps and loop */
    dec    %r15
    jmp    .Ltsteps

.Ldone:
    /* Epilogue: restore registers and return */
    pop    %rax
    pop    %rbx
    pop    %r8
    pop    %r9
    pop    %r10
    pop    %r11
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

    .size heat3d, .-heat3d
