/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 * A is an n x m row-major matrix: A[i*m + j].
 * s, p have m elements; q, r have n elements.
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T), SSE2/AVX/AVX2.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* 7th argument (r) is on the stack at 8(%rsp) at entry.
           Grab it before any push changes the offset.              */
        movq    8(%rsp), %r10

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Long-lived pointers (callee-saved regs).
           rdi = m, rsi = n are kept as-is / as the row countdown.   */
        movq    %rdx, %rbx              /* rbx  = A running pointer   */
        movq    %rcx, %r12              /* r12  = s base              */
        movq    %r9,  %r13              /* r13  = p base              */
        movq    %r10, %r14              /* r14  = r running pointer   */
        movq    %r8,  %r15              /* r15  = q running pointer   */

        /* =====================================================
           Phase A: s[0 .. m-1] = 0.0
           ===================================================== */
        movq    %r12, %r10              /* s running pointer          */
        vxorpd  %ymm7, %ymm7, %ymm7     /* +0.0 in all lanes          */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = m >> 2               */
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm7, (%r10)           /* 32 bytes of zeros          */
        addq    $32, %r10
        decq    %rcx
        jnz     .Lzero_vec
.Lzero_tail:
        movq    %rdi, %rcx
        andq    $3, %rcx                /* rcx = m & 3                */
        jz      .Lzero_done
.Lzero_scalar:
        vmovsd  %xmm7, (%r10)           /* exactly 8 bytes            */
        addq    $8, %r10
        decq    %rcx
        jnz     .Lzero_scalar
.Lzero_done:

        /* =====================================================
           Phase B: outer loop over rows i = 0 .. n-1 (countdown)
           ===================================================== */

        /* ---- row setup ---- */
.Lrow:
        vbroadcastsd (%r14), %ymm0      /* all lanes = r[i]           */
        vxorpd  %ymm1, %ymm1, %ymm1     /* q partial vector sums      */
        vxorpd  %xmm6, %xmm6, %xmm6     /* q tail scalar accumulator  */
        movq    %r12, %r10              /* s running pointer          */
        movq    %r13, %r11              /* p running pointer          */
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = m >> 2               */
        jz      .Lrow_tail

        /* ---- vector inner loop: 4 doubles per iteration ---- */
.Lrow_vec:
        vmovupd (%rbx), %ymm2           /* A[i, j .. j+3]             */
        vmovupd (%r11), %ymm3           /* p[j .. j+3]                */

        vmulpd  %ymm2, %ymm3, %ymm5     /* A * p                      */
        vaddpd  %ymm5, %ymm1, %ymm1     /* lane-wise q accumulation   */

        vmulpd  %ymm2, %ymm0, %ymm5     /* r[i] * A                   */
        vmovupd (%r10), %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4     /* s chunk += r[i]*A          */
        vmovupd %ymm4, (%r10)

        addq    $32, %rbx
        addq    $32, %r10
        addq    $32, %r11
        decq    %rcx
        jnz     .Lrow_vec

        /* ---- scalar tail: m & 3 elements (0..3), 8-byte accesses ---- */
.Lrow_tail:
        movq    %rdi, %rcx
        andq    $3, %rcx
        jz      .Lrow_reduce
.Lrow_tail_loop:
        vmovsd  (%rbx), %xmm2           /* A[i, j]                    */

        vmulsd  (%r11), %xmm2, %xmm5    /* A * p[j]                   */
        vaddsd  %xmm5, %xmm6, %xmm6     /* separate scalar accumulator
                                            (never disturbs ymm1)    */

        vmulsd  %xmm2, %xmm0, %xmm5     /* r[i] * A[i, j]             */
        vmovsd  (%r10), %xmm4
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10)           /* exactly 8 bytes            */

        addq    $8, %rbx
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jnz     .Lrow_tail_loop

        /* ---- reduce: q[i] = (l0+l1)+(l2+l3) + tail ---- */
.Lrow_reduce:
        vhaddpd %xmm1, %xmm1, %xmm1     /* [l0+l1, l2+l3]             */
        vunpckhpd %xmm1, %xmm1, %xmm2   /* low lane = l2+l3           */
        vaddsd  %xmm2, %xmm1, %xmm1     /* low lane = full vector sum */
        vaddsd  %xmm6, %xmm1, %xmm1     /* plus scalar tail           */
        vmovsd  %xmm1, (%r15)           /* q[i] = ...                 */

        addq    $8, %r15                /* next q element             */
        addq    $8, %r14                /* next r element             */
        decq    %rsi
        jnz     .Lrow

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg
