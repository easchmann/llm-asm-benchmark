/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m row-major matrix: A[i*m + j] == A[i][j].
 * s, p have m elements; q, r have n elements.
 * s, q are outputs; A, p, r are inputs.  All arrays are disjoint, m,n >= 1.
 *
 * x86-64 / System V AMD64 ABI, GNU assembler (AT&T), SSE2/AVX/AVX2.
 *
 * Notes on the fix:
 *   - q[i] is accumulated strictly in increasing j (scalar accumulator), so
 *     the result is bitwise identical to the reference C loop
 *         q[i] = q[i] + A[i*m + j]*p[j];
 *     (each individual product is still computed with SIMD, but the 4
 *     products of a chunk are added into the accumulator in the same order
 *     as the C source).  This also avoids the previous broken horizontal
 *     reduction, which only summed half of the vector lanes.
 *   - s[j] = s[j] + r[i]*A[i*m + j] is fully vectorized per element: each
 *     element is independent, so the per-row order is exactly preserved.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* 7th argument (r) lives at 8(%rsp) at entry; grab it before
           the pushes change the offset.                                */
        movq    8(%rsp), %r10

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Long-lived pointers (callee-saved).
           rdi = m (kept),  rsi = n (row countdown).                    */
        movq    %rdx, %rbx              /* rbx  = A running pointer    */
        movq    %rcx, %r12              /* r12  = s base               */
        movq    %r9,  %r13              /* r13  = p base               */
        movq    %r10, %r14              /* r14  = r running pointer    */
        movq    %r8,  %r15              /* r15  = q running pointer    */

        /* =====================================================
           Phase A: s[0 .. m-1] = 0.0
           ===================================================== */
        movq    %r12, %r10              /* s running pointer           */
        vxorpd  %ymm7, %ymm7, %ymm7     /* +0.0 in every lane          */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = m >> 2                */
        jz      .Lz_tail
.Lz_vec:
        vmovupd %ymm7, (%r10)           /* exactly 32 bytes            */
        addq    $32, %r10
        decq    %rcx
        jnz     .Lz_vec
.Lz_tail:
        movq    %rdi, %rcx
        andq    $3, %rcx                /* rcx = m & 3                 */
        jz      .Lz_done
.Lz_scalar:
        vmovsd  %xmm7, (%r10)           /* exactly 8 bytes             */
        addq    $8, %r10
        decq    %rcx
        jnz     .Lz_scalar
.Lz_done:

        /* =====================================================
           Phase B: outer loop over rows i = 0 .. n-1 (countdown)
           ===================================================== */
.Lrow:
        vbroadcastsd (%r14), %ymm0      /* all lanes = r[i]            */
        vxorpd  %xmm6, %xmm6, %xmm6     /* q[i] accumulator (strict)   */
        movq    %r12, %r10              /* s running pointer           */
        movq    %r13, %r11              /* p running pointer           */
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = m >> 2                */
        jz      .Lrow_tail

        /* ---- vector inner loop: 4 doubles per iteration ----
           j = 4k .. 4k+3 handled in memory order.                       */
.Lrow_vec:
        vmovupd (%rbx), %ymm2           /* A[i, j .. j+3]              */
        vmovupd (%r11), %ymm3           /* p[j .. j+3]                 */

        /* s[j .. j+3] += r[i] * A[i, j .. j+3]                          */
        vmulpd  %ymm2, %ymm0, %ymm5     /* r[i] * A chunk              */
        vmovupd (%r10), %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r10)           /* exactly 32 bytes            */

        /* q[i] += A[i,j]*p[j] for j = j+0,j+1,j+2,j+3  in that order.
           Products stay exact (no FMA / no reassociation), only the
           order in which they are added is kept strict.                 */
        vmulpd  %ymm2, %ymm3, %ymm5     /* P = A chunk * p chunk       */
        vaddsd  %xmm5, %xmm6, %xmm6     /* += A[j+0]*p[j+0]            */
        vunpckhpd %xmm5, %xmm5, %xmm7   /* xmm7 low = product j+1      */
        vaddsd  %xmm7, %xmm6, %xmm6     /* += A[j+1]*p[j+1]            */
        vextractf128 $1, %ymm5, %xmm7   /* xmm7 = [prod j+2, j+3]      */
        vaddsd  %xmm7, %xmm6, %xmm6     /* += A[j+2]*p[j+2]            */
        vunpckhpd %xmm7, %xmm7, %xmm7   /* xmm7 low = product j+3      */
        vaddsd  %xmm7, %xmm6, %xmm6     /* += A[j+3]*p[j+3]            */

        addq    $32, %rbx
        addq    $32, %r10
        addq    $32, %r11
        decq    %rcx
        jnz     .Lrow_vec

        /* ---- scalar tail: m & 3 elements (0..3), 8 byte accesses ---- */
.Lrow_tail:
        movq    %rdi, %rcx
        andq    $3, %rcx
        jz      .Lrow_store
.Lrow_tail_loop:
        vmovsd  (%rbx), %xmm2           /* A[i, j]                     */

        /* s[j] += r[i] * A[i, j]                                        */
        vmulsd  %xmm2, %xmm0, %xmm5     /* r[i] * A[i, j]              */
        vmovsd  (%r10), %xmm4
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10)           /* exactly 8 bytes             */

        /* q[i] += A[i, j] * p[j]                                        */
        vmulsd  %xmm2, %xmm5, %xmm5     /* placeholder: use p below    */
        vmulsd  (%r11), %xmm2, %xmm5    /* A[i,j] * p[j]               */
        vaddsd  %xmm5, %xmm6, %xmm6

        addq    $8, %rbx
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jnz     .Lrow_tail_loop

        /* ---- store q[i] ---- */
.Lrow_store:
        vmovsd  %xmm6, (%r15)           /* q[i] = accumulated sum      */

        addq    $8, %r15
        addq    $8, %r14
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

        .section .note.GNU-stack,"",@progbits
