/* gesummv: y = alpha*(A*x) + beta*(B*x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * AVX/FMA only (no AVX-512), no external calls, runtime-size n >= 1.
 *
 * Design note: for every row i the two dot products A[i]*x and B[i]*x are
 * fused into a single sweep over the row, and y[i] is written immediately.
 * This makes the scratch buffer `tmp' unnecessary (the specification only
 * says tmp *may* be used); it also avoids a second pass over x and an
 * extra n-element write/read round-trip.
 *
 * Register usage:
 *   callee-saved (pushed in prologue):
 *     rbx  = x base pointer
 *     r12  = outer (row) loop counter, counts down from n
 *     r13  = running y pointer (advanced 8 bytes per row)
 *     r14  = running A row base (advanced 8*n bytes per row)
 *     r15  = running B row base (advanced 8*n bytes per row)
 *   caller-saved scratch (no calls are made, so they are free):
 *     rdi  = n, kept for the whole function (row stride, tail bound)
 *     rsi  = vecLimit = n & ~3  (doubles covered by the vector part)
 *     rcx  = per-row vector index j, in doubles
 *     r10  = running x pointer for the vector part
 *     r11  = per-row pair-loop counter
 *     rax  = scalar-tail index j
 *     xmm0/1 (alpha/beta) are broadcast into ymm12/ymm13, then free.
 */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:                            /* rdi=n, xmm0=alpha, xmm1=beta,
                                       rsi=A, rdx=B, rcx=tmp, r8=x, r9=y */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save the argument pointers/values in long-lived registers. */
    movq  %r8,  %rbx                /* rbx = x                            */
    movq  %rsi, %r14                /* r14 = A                            */
    movq  %rdx, %r15                /* r15 = B                            */
    movq  %r9,  %r13                /* r13 = y                            */
    movq  %rdi, %r12                /* r12 = row counter = n              */

    /* Vector part covers floor to a multiple of 4 doubles per row. */
    movq  %rdi, %rsi
    andq  $-4, %rsi                 /* rsi = vecLimit = n & ~3            */

    /* Broadcast alpha/beta into all four lanes. */
    vbroadcastsd %xmm0, %ymm12      /* ymm12 = alpha, alpha, alpha, alpha */
    vbroadcastsd %xmm1, %ymm13      /* ymm13 = beta, beta, beta, beta     */

    /* ------------------------------------------------------------------
     * Outer loop over rows.
     * ------------------------------------------------------------------ */
.row_loop:
    xorl  %ecx, %ecx                /* rcx = vector index j = 0           */
    movq  %rbx, %r10                /* r10 = running x pointer            */

    vxorps %ymm8,  %ymm8,  %ymm8    /* accA chain 1                       */
    vxorps %ymm9,  %ymm9,  %ymm9    /* accB chain 1                       */
    vxorps %ymm10, %ymm10, %ymm10   /* accA chain 2                       */
    vxorps %ymm11, %ymm11, %ymm11   /* accB chain 2                       */
    vxorps %xmm6,  %xmm6,  %xmm6    /* scalar-tail accA                   */
    vxorps %xmm7,  %xmm7,  %xmm7    /* scalar-tail accB                   */

    /* ------------------------------------------------------------------
     * (b) Paired vector loop: two 4-double chunks (j..j+7) per iteration.
     *     r11 = vecLimit >> 3 = number of pairs of 4-double chunks.
     * ------------------------------------------------------------------ */
    movq  %rsi, %r11
    shrq  $3, %r11
    jmp   .Lpair_test
.Lpair_loop:
    vmovupd        (%r10),           %ymm14              /* x[j..j+3]      */
    vfmadd231pd    (%r14,%rcx,8),    %ymm14, %ymm8       /* accA += A*x    */
    vfmadd231pd    (%r15,%rcx,8),    %ymm14, %ymm9       /* accB += B*x    */
    vmovupd       32(%r10),           %ymm14              /* x[j+4..j+7]    */
    vfmadd231pd   32(%r14,%rcx,8),    %ymm14, %ymm10      /* accA2 += A*x   */
    vfmadd231pd   32(%r15,%rcx,8),    %ymm14, %ymm11      /* accB2 += B*x   */
    addq  $64, %r10
    addq  $8,  %rcx                 /* j += 8                             */
.Lpair_test:
    decq  %r11
    jns   .Lpair_loop

    /* ------------------------------------------------------------------
     * (c) Odd-chunk peel: vecLimit has bit 2 set iff chunk count is odd;
     *     process one extra 4-double chunk.
     * ------------------------------------------------------------------ */
    testl $4, %esi
    je    .Ltail
    vmovupd        (%r10),           %ymm14
    vfmadd231pd    (%r14,%rcx,8),    %ymm14, %ymm8
    vfmadd231pd    (%r15,%rcx,8),    %ymm14, %ymm9
    addq  $32, %r10
    addq  $4,  %rcx

    /* ------------------------------------------------------------------
     * (d) Scalar tail: j = vecLimit .. n-1 (0..3 iterations).
     * ------------------------------------------------------------------ */
.Ltail:
    movq  %rsi, %rax
    jmp   .Ltail_test
.Ltail_loop:
    vmovsd        (%rbx,%rax,8),      %xmm14              /* x[j]           */
    vfmadd231sd   (%r14,%rax,8),      %xmm14, %xmm6       /* accA += A*x    */
    vfmadd231sd   (%r15,%rax,8),      %xmm14, %xmm7       /* accB += B*x    */
    addq  $1, %rax
.Ltail_test:
    cmpq  %rdi, %rax
    jb    .Ltail_loop

    /* ------------------------------------------------------------------
     * (e) Horizontal reduction and final scaling.
     *     y[i] = alpha*accA_total + beta*accB_total
     * ------------------------------------------------------------------ */
    vaddpd       %ymm10, %ymm8, %ymm8            /* merge A chains      */
    vaddpd       %ymm11, %ymm9, %ymm9            /* merge B chains      */

    vextractf128 $1, %ymm8, %xmm2                /* high half of accA   */
    vaddpd       %xmm8,  %xmm2, %xmm2
    vunpckhpd    %xmm2,  %xmm2, %xmm3            /* xmm3 = lane 1       */
    vaddsd       %xmm3,  %xmm2, %xmm2
    vaddsd       %xmm6,  %xmm2, %xmm2            /* add scalar tail (A) */

    vextractf128 $1, %ymm9, %xmm3                /* high half of accB   */
    vaddpd       %xmm9,  %xmm3, %xmm3
    vunpckhpd    %xmm3,  %xmm3, %xmm4
    vaddsd       %xmm4,  %xmm3, %xmm3
    vaddsd       %xmm7,  %xmm3, %xmm3            /* add scalar tail (B) */

    vmulsd       %xmm12, %xmm2, %xmm2            /* accA * alpha        */
    vfmadd231sd  %xmm13, %xmm3, %xmm2            /* += accB * beta      */
    vmovsd       %xmm2, (%r13)                   /* y[i] = result       */

    /* ------------------------------------------------------------------
     * (f) Advance row state: A/B row bases += n*8 bytes, y += 8 bytes.
     * ------------------------------------------------------------------ */
    leaq  (%r14,%rdi,8), %r14
    leaq  (%r15,%rdi,8), %r15
    addq  $8, %r13

    decq  %r12
    jnz   .row_loop

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size gesummv, .-gesummv
