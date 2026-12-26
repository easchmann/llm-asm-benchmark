/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 *   q[i] = sum_{j=0..m-1} A[i][j] * p[j]        (i = 0..n-1)
 *   s[j] = sum_{i=0..n-1} A[i][j] * r[i]        (j = 0..m-1)
 *
 * A is an n x m matrix stored row-major: element (i,j) = A[i*m + j].
 *
 * x86-64 System V ABI, GNU assembler, AT&T syntax.
 * Uses AVX (256-bit packed double) + VEX scalar double ops; no FMA, no AVX-512.
 *
 * Structure:
 *   1) zero s[0..m-1]                       (s is output only)
 *   2) loop over the rows of A (single linear stream, row-major):
 *        walk the row:  s[j] += A[i][j] * r[i]     (s accumulated in memory)
 *                       acc    += A[i][j] * p[j]   (q accs in ymm1..ymm4)
 *        q[i] = horizontal sum of the accumulators
 *   3) vzeroupper / ret
 *
 * BUG FIX vs. the previous version:
 *   The scalar tail of the row used
 *       vaddsd  %xmm0, %xmm1, %xmm1
 *   i.e. it added straight into lane 0 of the ymm1 q accumulator.  A
 *   VEX-encoded scalar instruction zeroes bits MAXVL-1:128 of its
 *   destination register, so this wiped lanes 2 and 3 of ymm1 and lost all
 *   the contributions the 4-wide vector loop had collected earlier in the
 *   same row.  That is why exactly the sizes with m >= 4 and m % 4 != 0
 *   failed (7x13 and 13x7), while 1x1 (no vector work) and 300x517
 *   (m divisible by 4, no scalar tail) passed.
 *   The scalar tail now accumulates into xmm7, which is otherwise unused
 *   within a row, and xmm7 is added to the horizontal sum once at the end
 *   of the row reduction, when the upper lanes are no longer needed.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 7th argument (const double *r): [rsp+8] at entry = [rsp+40] now */
        movq    40(%rsp), %r12

        /*
         * ----------------------------------------------------------------
         * PHASE 1 : s = 0   (m doubles, 4-wide zero stores + scalar tail)
         *   r13 = s walk pointer, r15 = remaining element count
         * ----------------------------------------------------------------
         */
        movq    %rcx, %r13
        movq    %rdi, %r15
        vxorpd  %ymm0, %ymm0, %ymm0            /* all-lane +0.0 */

.Lzero_vec:
        cmpq    $4, %r15
        jl      .Lzero_tail
        vmovupd %ymm0, (%r13)                  /* s[j..j+3] = 0 */
        addq    $32, %r13
        subq    $4, %r15
        jmp     .Lzero_vec

.Lzero_tail:
        testq   %r15, %r15
        jz      .Lzero_done
.Lzero_loop:
        vmovsd  %xmm0, (%r13)                  /* single zero double */
        addq    $8, %r13
        decq    %r15
        jnz     .Lzero_loop
.Lzero_done:

        /*
         * ----------------------------------------------------------------
         * PHASE 2 : main double loop
         *   rsi   = rows left (n)
         *   rdx   = A walk  (never reset: end of row i = start of row i+1)
         *   r8    = q walk  (one store per row)
         *   r12   = r walk  (one broadcast load per row)
         *   rcx   = s base  (r13 reset from it every row)
         *   r9    = p base  (r14 reset from it every row)
         *   rdi   = m       (r15 reloaded from it every row)
         *   ymm5     = broadcast of r[i]
         *   ymm1..4  = q accumulators (vector part)
         *   xmm7     = q accumulator (scalar tail only)
         * ----------------------------------------------------------------
         */
.Lrow_loop:
        vbroadcastsd (%r12), %ymm5             /* ymm5 = r[i] in all lanes */
        movq    %rcx, %r13                     /* s walk */
        movq    %r9, %r14                      /* p walk */
        movq    %rdi, %r15                     /* columns left = m */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm7, %xmm7, %xmm7            /* scalar-tail q accumulator */

        /* -------- level 1: unrolled, 16 columns (128 bytes) per pass -------- */
.Lunroll:
        cmpq    $16, %r15
        jl      .Lvec

        vmovupd 0(%rdx), %ymm0                 /* A[i][j..j+3]          */
        vmulpd  %ymm5, %ymm0, %ymm6            /*   * r[i]              */
        vaddpd  0(%r13), %ymm6, %ymm6          /*   + s[j..j+3]         */
        vmovupd %ymm6, 0(%r13)                 /*   -> s[j..j+3]        */
        vmulpd  0(%r14), %ymm0, %ymm0          /* A * p[j..j+3]         */
        vaddpd  %ymm0, %ymm1, %ymm1            /* acc0 +=               */

        vmovupd 32(%rdx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm6
        vaddpd  32(%r13), %ymm6, %ymm6
        vmovupd %ymm6, 32(%r13)
        vmulpd  32(%r14), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2

        vmovupd 64(%rdx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm6
        vaddpd  64(%r13), %ymm6, %ymm6
        vmovupd %ymm6, 64(%r13)
        vmulpd  64(%r14), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3

        vmovupd 96(%rdx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm6
        vaddpd  96(%r13), %ymm6, %ymm6
        vmovupd %ymm6, 96(%r13)
        vmulpd  96(%r14), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        addq    $128, %rdx
        addq    $128, %r13
        addq    $128, %r14
        subq    $16, %r15
        jmp     .Lunroll

        /* -------- level 2: plain vector, 4 columns (32 bytes) per pass ------- */
.Lvec:
        cmpq    $4, %r15
        jl      .Lscalar
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm6
        vaddpd  (%r13), %ymm6, %ymm6
        vmovupd %ymm6, (%r13)
        vmulpd  (%r14), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        addq    $32, %rdx
        addq    $32, %r13
        addq    $32, %r14
        subq    $4, %r15
        jmp     .Lvec

        /*
         * -------- level 3: scalar tail, 0..3 columns ------------------------
         * NOTE: never write an XMM register that overlaps a live YMM
         * accumulator with a VEX scalar op (it zeroes the upper lanes).
         * The q contribution of the tail therefore goes to xmm7.
         */
.Lscalar:
        testq   %r15, %r15
        jz      .Lreduce
.Lscalar_loop:
        vmovsd  (%rdx), %xmm0                  /* a = A[i][j] */
        vmulsd  %xmm5, %xmm0, %xmm6            /* a*r[i]      */
        vaddsd  (%r13), %xmm6, %xmm6           /* s[j] +      */
        vmovsd  %xmm6, (%r13)                  /* -> s[j]     */
        vmulsd  (%r14), %xmm0, %xmm0           /* a*p[j]      */
        vaddsd  %xmm0, %xmm7, %xmm7            /* tail acc += */
        addq    $8, %rdx
        addq    $8, %r13
        addq    $8, %r14
        decq    %r15
        jnz     .Lscalar_loop

        /* -------- row epilogue: reduce accums, store q[i] --------------------- */
.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1            /* 4 partial sums */
        vextractf128 $1, %ymm1, %xmm2          /* high 128 bits */
        vaddpd  %xmm2, %xmm1, %xmm1            /* 2 doubles */
        vpermilpd $1, %xmm1, %xmm2             /* swap the two doubles */
        vaddsd  %xmm2, %xmm1, %xmm1            /* vector part total in low lane */
        vaddsd  %xmm7, %xmm1, %xmm1            /* + scalar-tail contribution */
        vmovsd  %xmm1, (%r8)                   /* q[i] = ... */

        addq    $8, %r8                        /* next q[i] */
        addq    $8, %r12                       /* next r[i] */
        decq    %rsi                           /* one row done */
        jnz     .Lrow_loop

        /*
         * ----------------------------------------------------------------
         * PHASE 3 : epilogue
         * ----------------------------------------------------------------
         */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
