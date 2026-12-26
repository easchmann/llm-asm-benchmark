/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *  A : n x m matrix, row-major  ->  A[i][j] == A[i*m + j]
 *  s : m elements (output, zeroed first)
 *  p : m elements
 *  q : n elements (output)
 *  r : n elements
 *
 *  q[i] = sum_j A[i][j] * p[j]
 *  s[j] += r[i] * A[i][j]      (accumulated for every row i)
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512), calls no function.
 *
 * Register map inside the function:
 *   r12 = m
 *   r13 = n (row counter)
 *   r14 = pointer to the current row of A
 *   r15 = base of s
 *   rbp = base of p
 *   rbx = running pointer into r
 *   r10 = running pointer into q
 *   ymm14 = r[i] broadcast to all 4 lanes
 *   ymm4, ymm6 = 4-lane accumulators for the dot product q[i]
 *   xmm8 = scalar accumulator for the tail of the dot product
 *   rdi/rsi/rdx/rax/rcx = element pointers / loop counters (A[i], s, p)
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* --- callee-saved registers --- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- save arguments --- */
        movq    %rdi, %r12              /* m                        */
        movq    %rsi, %r13              /* n                        */
        movq    %rdx, %r14              /* A (running row pointer)  */
        movq    %rcx, %r15              /* s                        */
        movq    %r8,  %r10              /* q (running pointer)      */
        movq    %r9,  %rbx              /* r (running pointer)      */
        movq    56(%rsp), %rbp          /* p (7th arg, on the stack,
                                           8 + 6 saved registers)   */

        /* =================================================================
         *  s <- 0  for all m entries
         * ================================================================= */
        vxorpd  %ymm0, %ymm0, %ymm0     /* all-zero vector          */
        movq    %r15, %rdi              /* destination pointer      */
        movq    %r12, %rax              /* m                        */

        movq    %rax, %rcx
        shrq    $3, %rcx                /* m / 8                    */
        jz      .Lzero4
.Lzero8:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, 32(%rdi)
        addq    $64, %rdi
        decq    %rcx
        jnz     .Lzero8

.Lzero4:
        movq    %rax, %rcx
        andq    $4, %rcx                /* 4 elements left?         */
        jz      .Lzero1
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi

.Lzero1:
        movq    %rax, %rcx
        andq    $3, %rcx                /* m & 3  (0 .. 3)          */
        jz      .Lzero_done
.Lzero1_loop:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero1_loop
.Lzero_done:

        /* =================================================================
         *  main loop: for each row i of A
         * ================================================================= */
        .p2align 4
.Lrow:
        vxorpd  %ymm4, %ymm4, %ymm4     /* dot accumulators         */
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm8, %ymm8, %ymm8     /* scalar tail accumulator  */
        vbroadcastsd (%rbx), %ymm14     /* r[i] splatted to 4 lanes */

        movq    %r14, %rdi              /* write ptr -> A[i]        */
        movq    %r15, %rsi              /* write ptr -> s           */
        movq    %rbp, %rdx              /* read  ptr -> p           */

        movq    %r12, %rax
        shrq    $3, %rax                /* m / 8  eight-element it. */
        jz      .Lrow4

        .p2align 4
.Lrow8:
        vmovupd (%rdi), %ymm0           /* A[i][j .. j+3]           */
        vmovupd 32(%rdi), %ymm2         /* A[i][j+4 .. j+7]         */
        vmulpd  (%rdx), %ymm0, %ymm1    /* A * p                    */
        vmulpd  32(%rdx), %ymm2, %ymm3
        vaddpd  %ymm1, %ymm4, %ymm4     /* accumulate q[i]          */
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm14, %ymm0, %ymm5    /* r[i] * A                 */
        vmulpd  %ymm14, %ymm2, %ymm7
        vaddpd  (%rsi), %ymm5, %ymm5    /* s[j] += r[i] * A         */
        vaddpd  32(%rsi), %ymm7, %ymm7
        vmovupd %ymm5, (%rsi)
        vmovupd %ymm7, 32(%rsi)
        addq    $64, %rdi
        addq    $64, %rdx
        addq    $64, %rsi
        decq    %rax
        jnz     .Lrow8

.Lrow4:                                 /* possibly 4 leftover elem.*/
        movq    %r12, %rcx
        andq    $4, %rcx
        jz      .Lrow1
        vmovupd (%rdi), %ymm0
        vmulpd  (%rdx), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm14, %ymm0, %ymm5
        vaddpd  (%rsi), %ymm5, %ymm5
        vmovupd %ymm5, (%rsi)
        addq    $32, %rdi
        addq    $32, %rdx
        addq    $32, %rsi

.Lrow1:                                 /* 0 .. 3 scalar leftovers  */
        movq    %r12, %rcx
        andq    $3, %rcx
        jz      .Lreduce
.Lrow1_loop:
        vmovsd  (%rdi), %xmm0           /* A[i][j]                  */
        vmovsd  (%rdx), %xmm1           /* p[j]                     */
        vmulsd  %xmm1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm8, %xmm8     /* dot product tail         */
        vmulsd  %xmm14, %xmm0, %xmm3    /* r[i] * A[i][j]           */
        vaddsd  (%rsi), %xmm3, %xmm3    /* + s[j]                   */
        vmovsd  %xmm3, (%rsi)
        addq    $8, %rdi
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lrow1_loop

        /* --- horizontal reduction: q[i] = sum of all accumulators --- */
.Lreduce:
        vextractf128 $1, %ymm4, %xmm5   /* high half of ymm4        */
        vaddpd  %xmm5, %xmm4, %xmm4
        vextractf128 $1, %ymm6, %xmm5   /* high half of ymm6        */
        vaddpd  %xmm5, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4     /* 4 partial sums           */
        vaddsd  %xmm8, %xmm4, %xmm4     /* + scalar tail            */
        vshufpd $1, %xmm4, %xmm4, %xmm5 /* swap the two doubles     */
        vaddsd  %xmm5, %xmm4, %xmm4     /* final sum in low lane    */
        vmovsd  %xmm4, (%r10)           /* store q[i]               */

        /* --- next row --- */
        addq    $8, %r10                /* q++                      */
        addq    $8, %rbx                /* r++                      */
        leaq    (%r14,%r12,8), %r14     /* A += m  (next row)       */
        decq    %r13
        jnz     .Lrow

        /* --- epilogue --- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
