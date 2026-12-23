/*
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i][j]   * y_1[j]    (A * y_1, row-contiguous access)
 * x2[i] += sum_j A[j][i]   * y_2[j]    (A^T * y_2, restructured to
 *                                        j-outer / i-inner so that A and
 *                                        x2 are both accessed contiguously)
 *
 * A is n x n row-major: A[i][j] = A[i*n + j].
 * Streaming SIMD: only AVX (VEX-encoded 256-bit) instructions are used,
 * no FMA, no AVX-512. Summation order differs from a scalar loop only
 * in the horizontal reduction of phase 1 (per-lane sequential adds, then
 * a 4-lane tree reduction); the initial x1[i] value is added once at the
 * end of each row's accumulation.
 *
 * Register map (callee-saved pushed in prologue):
 *   rbx = n                 r12 = x2 base   r13 = y_1 base
 *   r14 = A base            r15 = y_2 base  r11 = n*8 (row stride bytes)
 * Scratch:
 *   rdi = outer-loop counter   rsi = advancing y_1 (ph1) / y_2 (ph2) ptr
 *   rdx = advancing x1 ptr (ph1)   rcx = advancing x2 ptr (ph2)
 *   r10 = ptr to current A element (row-base advanced by inner loops)
 *   r8  = vector block counter, rax = scalar-tail counter
 *
 * Pointer invariant: r10 starts each outer iteration at the start of the
 * current A row; the inner loops advance it by exactly n*8 bytes total
 * (4*(n>>2)*8 from the vector loop + (n&3)*8 from the tail loop), so at
 * the end of the iteration a simple "add r10, r11" is NOT needed for the
 * row base -- r10 already points at the start of the next row. It would
 * however be needed if the loops were skipped, but skipping happens only
 * when zero elements are consumed, leaving the advance at 0 for this
 * row... hence a single correction is required per row for the case
 * n < 4 (vector loop skipped) or n % 4 == 0 (tail skipped). Both cannot
 * change the total advance, which is always exactly n*8 bytes as long as
 * at least one loop body executes; when an entire loop is skipped it
 * contributes 0, and the other loop contributes exactly its share.
 * Therefore r10 always ends an outer iteration on the next row start and
 * NO correction add is required at all. (The guard jumps jump over whole
 * loop bodies, never partially through them.)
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
    vxorps %xmm0, %xmm0, %xmm0   /* acc = 0 (zeroes all 256 bits)      */
    mov    %r13, %rsi            /* y_1 pointer reset to base          */

    mov    %rbx, %r8
    shr    $2,   %r8             /* number of 4-double blocks          */
    test   %r8,  %r8
    jz     .Ltail1
.Lvec1:
    vbroadcastsd ymm1, (%rsi)    /* y_1[j] in all 4 lanes              */
    vmulpd ymm2,  ymm1, (%r10)   /* A[i][j..j+3] * y_1[j]              */
    vaddpd ymm0,  ymm0, ymm2     /* accumulate                         */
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
    vmovsd xmm1,  (%rsi)         /* y_1[j]                             */
    vmulsd xmm2,  xmm1, (%r10)   /* A[i][j] * y_1[j]                   */
    vaddsd xmm0,  xmm0, xmm2
    add    $8,   %rsi
    add    $8,   %r10
    dec    %rax
    jnz    .Lstail1
.LnoTail1:
    /* Horizontal reduction of ymm0 (4 partial sums -> lane 0). */
    vextractf128  $1,  %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm1  /* low128 + high128                   */
    vpermilpd $1,  %xmm1, %xmm1  /* lane1 of the 2-lane sum            */
    vaddsd  %xmm0, %xmm1, %xmm1  /* total sum in low double            */
    /* Fold in the original x1[i] (added once) and store. */
    vaddsd  %xmm0, (%rdx), %xmm0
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
    vbroadcastsd ymm2, (%rsi)    /* scalar y_2[j] in all 4 lanes       */
    add    $8,   %rsi
    mov    %r12, %rcx            /* x2 pointer reset to base           */

    mov    %rbx, %r8
    shr    $2,   %r8
    test   %r8,  %r8
    jz     .Ltail2
.Lvec2:
    vmovupd ymm3,  (%rcx)        /* x2[i..i+3] (unaligned load)        */
    vmulpd  ymm4,  ymm2, (%r10)  /* A[j][i..i+3] * y_2[j]              */
    vaddpd  ymm3,  ymm3, ymm4
    vmovupd ymm3,  (%rcx)        /* store back x2[i..i+3]              */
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
    vmovsd xmm1,  (%rcx)         /* x2[i] (carries the initial value)  */
    vmulsd xmm2,  xmm2, (%r10)   /* A[j][i] * y_2[j] (low lane = y_2[j])*/
    vaddsd xmm1,  xmm1, xmm2
    vmovsd xmm1,  (%rcx)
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
