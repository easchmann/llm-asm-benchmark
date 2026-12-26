        .text
        .globl  dot
        .type   dot, @function

/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: rdi = n, rsi = x, rdx = y, result in xmm0.
 * Only caller-saved registers are used, so no prologue/epilogue and no
 * stack frame are required.
 *
 * Register map:
 *   rdi  = remaining element count (starts as n)
 *   rsi  = base pointer of x (never modified)
 *   rdx  = base pointer of y (never modified)
 *   rcx  = byte offset i*8 into both arrays (starts at 0)
 *   ymm0 = vector accumulator A (4 doubles)
 *   ymm1 = vector accumulator B (4 doubles)
 *   ymm2/ymm3 = temporaries for x sub-vectors
 *   xmm0 = scalar result after the horizontal reduction
 *   xmm1 = temporary (reduction / scalar tail)
 */
dot:
        vxorpd  %ymm0, %ymm0, %ymm0      /* accumulator A = 0.0 */
        vxorpd  %ymm1, %ymm1, %ymm1      /* accumulator B = 0.0 */
        xorq    %rcx, %rcx               /* byte offset = 0 */

/* ------------------------------------------------------------------ *
 * Phase A: main loop, 8 doubles (64 bytes) per iteration.
 * ------------------------------------------------------------------ */
.Lloop8:
        cmpq    $8, %rdi
        jl      .Lloop4                  /* fewer than 8 elements left */

        vmovupd (%rsi,%rcx,1), %ymm2     /* x[i .. i+3]   */
        vmovupd 32(%rsi,%rcx,1), %ymm3   /* x[i+4 .. i+7] */
        vmulpd  (%rdx,%rcx,1), %ymm2, %ymm2    /* *= y[i .. i+3]   */
        vmulpd  32(%rdx,%rcx,1), %ymm3, %ymm3  /* *= y[i+4 .. i+7] */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $64, %rcx                /* 8 doubles * 8 bytes */
        subq    $8, %rdi
        jmp     .Lloop8

/* ------------------------------------------------------------------ *
 * Phase B: 4 doubles (32 bytes) per step, runs at most once here.
 * ------------------------------------------------------------------ */
.Lloop4:
        cmpq    $4, %rdi
        jl      .Lreduce                 /* fewer than 4 elements left */

        vmovupd (%rsi,%rcx,1), %ymm2     /* x[i .. i+3] */
        vmulpd  (%rdx,%rcx,1), %ymm2, %ymm2    /* *= y[i .. i+3] */
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $32, %rcx                /* 4 doubles * 8 bytes */
        subq    $4, %rdi
        jmp     .Lloop4

/* ------------------------------------------------------------------ *
 * Horizontal reduction of the vector accumulators into xmm0.
 * ------------------------------------------------------------------ */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0      /* merge the two accumulators */
        vextractf128 $1, %ymm0, %xmm1    /* high 128 bits -> xmm1      */
        vaddpd  %xmm1, %xmm0, %xmm0      /* two partial sums           */
        vpermilpd $1, %xmm0, %xmm1       /* swap the two lanes         */
        vaddsd  %xmm1, %xmm0, %xmm0      /* total vector sum in low 64 */

/* ------------------------------------------------------------------ *
 * Phase C: scalar tail, 0..3 remaining elements.
 * ------------------------------------------------------------------ */
.Ltail:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovsd  (%rsi,%rcx,1), %xmm1      /* x[i] */
        vmulsd  (%rdx,%rcx,1), %xmm1, %xmm1  /* *= y[i] */
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8, %rcx                 /* 1 double */
        decq    %rdi
        jmp     .Ltail

.Ldone:
        vzeroupper                       /* keep upper halves clean */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
