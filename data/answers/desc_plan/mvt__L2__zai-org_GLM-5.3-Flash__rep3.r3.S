/*
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i][j] * y_1[j]   (A * y_1, row-contiguous access)
 * x2[i] += sum_j A[j][i] * y_2[j]   (A^T * y_2, restructured to
 *                                    j-outer / i-inner so that both A
 *                                    row j and x2 are accessed contiguously)
 *
 * A is n x n row-major: A[i][j] = A[i*n + j].
 * Only AVX (VEX-encoded, 256-bit) instructions are used: no FMA, no AVX-512.
 *
 * Register map (callee-saved pushed in prologue):
 *   rbx = n                 r12 = x2 base   r13 = y_1 base
 *   r14 = A base            r15 = y_2 base  r11 = n*8 (row stride bytes)
 * Scratch:
 *   rdi = outer-loop counter   rsi = advancing y_1 (ph1) / y_2 (ph2) ptr
 *   rdx = advancing x1 ptr (ph1)   rcx = advancing x2 ptr (ph2)
 *   r10 = ptr to current A element
 *   r8  = vector block counter, rax = scalar-tail counter
 *
 * Pointer invariant: r10 starts each outer iteration at the start of the
 * current A row; the inner loops advance it by exactly n*8 bytes in total
 * (4*(n>>2)*8 from the vector loop + (n&3)*8 from the tail loop), so at the
 * end of the iteration r10 already points at the start of the next row and
 * no correction add is required. When one of the loops is skipped by its
 * test/jz guard, the other loop still consumes its exact share, so the
 * total advance is always n*8 bytes.
 *
 * IMPORTANT (fix for the previous version): VEX-encoded scalar operations
 * (vaddsd/vmulsd/vmovsd with an xmm destination) zero the upper 128 bits of
 * the ymm destination register. The phase-1 scalar tail therefore must NOT
 * accumulate directly into the vector accumulator ymm0, or it would destroy
 * the four-vector partial sums whenever n % 4 != 0. The tail now accumulates
 * into a separate xmm register (xmm5/ymm5) that is merged afterwards.
 */

    .text
    .globl mvt
    .type  mvt, @function
mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Save arguments into callee-saved registers. */
    mov    %rdi, %rbx            /* rbx = n                            */
    mov    %rdx, %r12            /* r12 = x2 base (needed in phase 2)  */
    mov    %rcx, %r13            /* r13 = y_1 base                     */
    mov    %r9,  %r14            /* r14 = A base                       */
    mov    %r8,  %r15            /* r15 = y_2 base                     */

    mov    %rsi, %rdx            /* rdx = advancing x1 pointer         */
    mov    %rbx, %r11
    shl    $3,   %r11            /* r11 = n*8 = A row stride in bytes  */

/* ------------------------------------------------------------------ */
/* PHASE 1: x1[i] += sum_j A[i][j] * y_1[j]                            */
/* ------------------------------------------------------------------ */
    mov    %r14, %r10            /* r10 = A row 0 start                */
    mov    %rbx, %rdi            /* outer counter = n (over i)         */
.Louter1:
    vxorps %xmm0, %xmm0, %xmm0   /* vec acc = 0 (zeroes all 256 bits)  */
    vxorps %xmm5, %xmm5, %xmm5   /* scalar tail acc = 0                */
    mov    %r13, %rsi            /* y_1 pointer reset to base          */

    mov    %rbx, %r8
    shr    $2,   %r8             /* number of 4-double blocks          */
    test   %r8,  %r8
    jz     .Ltail1
.Lvec1:
    vmovupd (%rsi), %ymm1        /* y_1[j..j+3] (unaligned load)       */
    vmulpd (%r10), %ymm1, %ymm2  /* A[i][j..j+3] * y_1[j..j+3]         */
    vaddpd %ymm2, %ymm0, %ymm0   /* accumulate                         */
    add    $32,  %rsi
    add    $32,  %r10
    dec    %r8
    jnz    .Lvec1
.Ltail1:
    mov    %rbx, %rax
    and    $3,   %rax            /* remaining (n & 3) elements         */
    test   %rax, %rax
    jz     .LnoTail1
.Lstail1:
    vmovsd (%rsi), %xmm1         /* y_1[j]                             */
    vmulsd (%r10), %xmm1, %xmm2  /* A[i][j] * y_1[j]                   */
    vaddsd %xmm2, %xmm5, %xmm5   /* accumulate in xmm5, NOT in xmm0!   */
    add    $8,   %rsi
    add    $8,   %r10
    dec    %rax
    jnz    .Lstail1
.LnoTail1:
    /* Horizontal reduction: vector partial sums + scalar tail -> lane 0. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0  /* low128 + high128                   */
    vaddsd  %xmm5, %xmm0, %xmm0  /* add tail sum to lane 0 (upper z)   */
    vpermilpd $1, %xmm0, %xmm1   /* swap the two remaining lanes       */
    vaddsd  %xmm1, %xmm0, %xmm0  /* total sum in low double            */
    /* Fold in the original x1[i] (added once) and store. */
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add    $8,   %rdx            /* next x1 element                    */
    /* r10 has advanced exactly n*8 bytes this row => next row start. */
    dec    %rdi
    jnz    .Louter1

/* ------------------------------------------------------------------ */
/* PHASE 2: x2[i] += sum_j A[j][i] * y_2[j]                            */
/* Restructured as j-outer / i-inner: for each j (row of A), do        */
/* x2[i] += A[j][i] * y_2[j] for all i. Both A row j and x2 are then   */
/* accessed contiguously, and the final x2[i] holds                    */
/* x2_init[i] + sum_j A[j][i]*y_2[j] in increasing j order, i.e.       */
/* exactly the required result (the initial value is read/written      */
/* inside the loop, so no special handling is needed).                 */
/* ------------------------------------------------------------------ */
    mov    %r14, %r10            /* r10 = A row 0 start                */
    mov    %r15, %rsi            /* advancing y_2 pointer              */
    mov    %rbx, %rdi            /* outer counter = n (over j)         */
.Louter2:
    vbroadcastsd (%rsi), %ymm2   /* scalar y_2[j] in all 4 lanes       */
    add    $8,   %rsi
    mov    %r12, %rcx            /* x2 pointer reset to base           */

    mov    %rbx, %r8
    shr    $2,   %r8
    test   %r8,  %r8
    jz     .Ltail2
.Lvec2:
    vmovupd (%rcx), %ymm3        /* x2[i..i+3] (unaligned load)        */
    vmulpd  (%r10), %ymm2, %ymm4 /* A[j][i..i+3] * y_2[j]              */
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)        /* store back x2[i..i+3]              */
    add    $32,  %rcx
    add    $32,  %r10
    dec    %r8
    jnz    .Lvec2
.Ltail2:
    mov    %rbx, %rax
    and    $3,   %rax
    test   %rax, %rax
    jz     .LnoTail2
.Lstail2:
    vmovsd (%rcx), %xmm1         /* x2[i] (carries the initial value)  */
    vmulsd (%r10), %xmm2, %xmm3  /* A[j][i] * y_2[j] (xmm2 preserved)  */
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    add    $8,   %rcx
    add    $8,   %r10
    dec    %rax
    jnz    .Lstail2
.LnoTail2:
    /* r10 has advanced exactly n*8 bytes this row => next row start. */
    dec    %rdi
    jnz    .Louter2

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size mvt, .-mvt
