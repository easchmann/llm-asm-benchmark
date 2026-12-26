/*
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is an n x m row-major matrix (element (i,j) = A[i*m + j]).
 *  Computes:
 *      s[j] = sum_i A[i*m + j] * r[i]      ( s = A^T * r , length m )
 *      q[i] = sum_j A[i*m + j] * p[j]      ( q = A  * p , length n )
 *
 *  System V AMD64 ABI (x86-64 Linux):
 *      rdi = m     rsi = n     rdx = A     rcx = s
 *      r8  = q     r9  = p     8(%rsp) = r  (7th argument, on the stack)
 *
 *  Only SSE2 / AVX / AVX2 instructions (256-bit) are used, no AVX-512,
 *  no calls to other functions.
 *
 *  Registers kept for the whole routine:
 *      r12 = m, r13 = rows left, r14 = A (current row),
 *      r15 = s (base), rbx = q (current element), r10 = p (base),
 *      r11 = r (current element)
 *  Scratch: rax (byte offset inside row), rsi (elements left in row),
 *           rdi (zeroing cursor)
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .align  16
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after 5 pushes the 7th argument lives at 48(%rsp) */

        movq    %rdi, %r12              /* m                    */
        movq    %rsi, %r13              /* n                    */
        movq    %rdx, %r14              /* A                    */
        movq    %rcx, %r15              /* s                    */
        movq    %r8,  %rbx              /* q                    */
        movq    %r9,  %r10              /* p                    */
        movq    48(%rsp), %r11          /* r                    */

        /* ---------------------------------------------------------- *
         * 1) zero the output vector s (m elements), since s is an
         *    accumulator that starts from 0.
         * ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r15, %rdi              /* cursor over s        */
        movq    %r12, %rax              /* counter = m          */
.Lzero_loop:
        cmpq    $4, %rax
        jb      .Lzero_tail
        vmovupd %ymm0, (%rdi)           /* 4 doubles at a time  */
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lzero_loop
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lrow_init
.Lzero_tail_loop:
        movq    $0, (%rdi)              /* one leftover double  */
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_tail_loop

        /* ---------------------------------------------------------- *
         * 2) main loop over the rows of A.  Every row is loaded only
         *    once: it is used both for q[i] (dot product with p) and
         *    for the update  s += row * r[i].
         *    ymm15 = r[i] broadcast to 4 lanes
         *    ymm0..ymm3 = dot-product accumulators for q
         *    ymm13      = scalar accumulator for the (<=3) leftovers
         * ---------------------------------------------------------- */
.Lrow_init:
        testq   %r13, %r13
        jz      .Ldone

.Lrow_loop:
        vbroadcastsd (%r11), %ymm15     /* r[i] in all 4 lanes  */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm13, %ymm13, %ymm13  /* scalar q accumulator */

        xorq    %rax, %rax              /* byte offset in row   */
        movq    %r12, %rsi              /* elements left in row */

        cmpq    $16, %rsi
        jb      .Lrow_v4

        /* 16 doubles (4 chunks of 4) per iteration, unrolled */
.Lrow_block:
        /* --- chunk 0 (offset 0): load --- */
        vmovupd     (%r14,%rax), %ymm4  /* A                    */
        vmovupd     (%r10,%rax), %ymm5  /* p                    */
        vmovupd     (%r15,%rax), %ymm6  /* s                    */
        /* --- chunk 1 (offset 32): load --- */
        vmovupd   32(%r14,%rax), %ymm8  /* A                    */
        vmovupd   32(%r10,%rax), %ymm9  /* p                    */
        vmovupd   32(%r15,%rax), %ymm10 /* s                    */
        /* --- chunk 0: compute --- */
        vmulpd  %ymm4, %ymm5, %ymm5     /* A * p                */
        vmulpd  %ymm4, %ymm15, %ymm4    /* A * r[i]             */
        vaddpd  %ymm5, %ymm0, %ymm0     /* q acc 0             */
        vaddpd  %ymm6, %ymm4, %ymm4     /* s + A*r[i]          */
        vmovupd %ymm4, (%r15,%rax)      /* store s              */
        /* --- chunk 2 (offset 64): load (reuses ymm4..6) --- */
        vmovupd   64(%r14,%rax), %ymm4
        vmovupd   64(%r10,%rax), %ymm5
        vmovupd   64(%r15,%rax), %ymm6
        /* --- chunk 1: compute --- */
        vmulpd  %ymm8, %ymm9, %ymm9
        vmulpd  %ymm8, %ymm15, %ymm8
        vaddpd  %ymm9, %ymm1, %ymm1     /* q acc 1              */
        vaddpd  %ymm10, %ymm8, %ymm8
        vmovupd %ymm8, 32(%r15,%rax)
        /* --- chunk 3 (offset 96): load (reuses ymm8..10) --- */
        vmovupd   96(%r14,%rax), %ymm8
        vmovupd   96(%r10,%rax), %ymm9
        vmovupd   96(%r15,%rax), %ymm10
        /* --- chunk 2: compute --- */
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm15, %ymm4
        vaddpd  %ymm5, %ymm2, %ymm2     /* q acc 2              */
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, 64(%r15,%rax)
        /* --- chunk 3: compute --- */
        vmulpd  %ymm8, %ymm9, %ymm9
        vmulpd  %ymm8, %ymm15, %ymm8
        vaddpd  %ymm9, %ymm3, %ymm3     /* q acc 3              */
        vaddpd  %ymm10, %ymm8, %ymm8
        vmovupd %ymm8, 96(%r15,%rax)

        addq    $128, %rax
        subq    $16, %rsi
        cmpq    $16, %rsi
        jae     .Lrow_block

        /* remaining full vectors of 4 doubles */
.Lrow_v4:
        cmpq    $4, %rsi
        jb      .Lrow_scalar
.Lrow_v4_loop:
        vmovupd (%r14,%rax), %ymm4      /* A                    */
        vmovupd (%r10,%rax), %ymm5      /* p                    */
        vmovupd (%r15,%rax), %ymm6      /* s                    */
        vmulpd  %ymm4, %ymm5, %ymm5     /* A * p                */
        vmulpd  %ymm4, %ymm15, %ymm4    /* A * r[i]             */
        vaddpd  %ymm5, %ymm0, %ymm0     /* q acc                */
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rax)
        addq    $32, %rax
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lrow_v4_loop

        /* scalar tail: 0..3 leftover elements */
.Lrow_scalar:
.Lrow_scalar_loop:
        testq   %rsi, %rsi
        jz      .Lrow_reduce
        vmovsd  (%r14,%rax), %xmm4      /* A[j]                 */
        vmovsd  (%r10,%rax), %xmm5      /* p[j]                 */
        vmulsd  %xmm4, %xmm5, %xmm5     /* A[j] * p[j]          */
        vaddsd  %xmm5, %xmm13, %xmm13   /* q acc scalar         */
        vmulsd  %xmm15, %xmm4, %xmm5    /* A[j] * r[i](low lane)*/
        vaddsd  (%r15,%rax), %xmm5, %xmm5
        vmovsd  %xmm5, (%r15,%rax)      /* s[j] update          */
        addq    $8, %rax
        decq    %rsi
        jmp     .Lrow_scalar_loop

        /* horizontal sum of ymm0..ymm3 (+ scalar leftovers) -> q[i] */
.Lrow_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     /* 4 partial sums       */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0     /* 2 partial sums       */
        vpermilpd $1, %xmm0, %xmm2      /* swap lanes           */
        vaddsd  %xmm2, %xmm0, %xmm0     /* 1 partial sum        */
        vaddsd  %xmm13, %xmm0, %xmm0    /* + scalar leftovers   */
        vmovsd  %xmm0, (%rbx)           /* q[i] = A[i] . p      */

        /* advance to the next row */
        addq    $8, %rbx                /* q[*]                 */
        addq    $8, %r11                /* r[*]                 */
        leaq    (%r14,%r12,8), %r14     /* A += m doubles        */
        decq    %r13
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section        .note.GNU-stack,"",@progbits
