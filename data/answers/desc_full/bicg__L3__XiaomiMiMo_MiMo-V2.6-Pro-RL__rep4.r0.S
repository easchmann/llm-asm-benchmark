/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix, row-major: A[i*m + j].
 *
 *   s[j] = sum_{i=0..n-1} r[i] * A[i*m + j]     (m elements)
 *   q[i] = sum_{j=0..m-1} A[i*m + j] * p[j]     (n elements)
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T).  Uses AVX/AVX2 at most.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 5 pushes: the 7th argument (r) is now at 48(%rsp) */

        /* fixed pointers / sizes */
        movq    %rdi, %r14              /* r14 = m          */
        movq    %rsi, %r13              /* r13 = n          */
        movq    %rdx, %r12              /* r12 = A (row ptr)*/
        movq    %r8,  %rbx              /* rbx = q          */
        movq    48(%rsp), %r15          /* r15 = r          */
        /* %rcx = s , %r9 = p stay in place */

        /* ---------------- s = 0 (m doubles) ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rdi              /* store pointer    */
        movq    %r14, %rax              /* remaining count  */
        cmpq    $4, %rax
        jb      .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scal:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_scal
.Lzero_done:

        /* ---------------- main loop over rows -------------- */
        testq   %r13, %r13
        jz      .Lexit

        .p2align 4
.Lrow:
        vmovsd  (%r15), %xmm0                   /* xmm0 = r[i]        */
        vbroadcastsd (%r15), %ymm1              /* ymm1 = r[i] x 4    */
        vxorpd  %ymm2, %ymm2, %ymm2             /* q accumulator lo   */
        vxorpd  %ymm3, %ymm3, %ymm3             /* q accumulator hi   */
        vxorpd  %xmm13, %xmm13, %xmm13          /* scalar tail acc    */

        movq    %r12, %rdi                      /* A row pointer      */
        movq    %rcx, %rsi                      /* s pointer          */
        movq    %r9,  %rdx                      /* p pointer          */

        movq    %r14, %r8
        shrq    $3, %r8                         /* m / 8 blocks       */
        jz      .Lrem

        .p2align 4
.Lloop8:
        /* load 8 elements of the row, of p and of s */
        vmovupd (%rdi), %ymm4                   /* A[j+0..3]          */
        vmovupd 32(%rdi), %ymm5                 /* A[j+4..7]          */
        vmovupd (%rdx), %ymm6                   /* p[j+0..3]          */
        vmovupd 32(%rdx), %ymm7                 /* p[j+4..7]          */
        vmovupd (%rsi), %ymm8                   /* s[j+0..3]          */
        vmovupd 32(%rsi), %ymm9                 /* s[j+4..7]          */

        /* s += r[i] * A */
        vmulpd  %ymm1, %ymm4, %ymm10
        vmulpd  %ymm1, %ymm5, %ymm11
        vaddpd  %ymm8, %ymm10, %ymm8
        vaddpd  %ymm9, %ymm11, %ymm9
        vmovupd %ymm8, (%rsi)
        vmovupd %ymm9, 32(%rsi)

        /* q acc += A * p */
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm4, %ymm2
        vaddpd  %ymm3, %ymm5, %ymm3

        addq    $64, %rdi
        addq    $64, %rdx
        addq    $64, %rsi
        decq    %r8
        jnz     .Lloop8

        /* ---- remainder: (m & 7) elements ---- */
.Lrem:
        movq    %r14, %r8
        andq    $7, %r8
        jz      .Lreduce
        cmpq    $4, %r8
        jb      .Ltails

        /* one 4-wide chunk */
        vmovupd (%rdi), %ymm4
        vmovupd (%rdx), %ymm6
        vmovupd (%rsi), %ymm8
        vmulpd  %ymm1, %ymm4, %ymm10
        vaddpd  %ymm8, %ymm10, %ymm8
        vmovupd %ymm8, (%rsi)
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm2
        addq    $32, %rdi
        addq    $32, %rdx
        addq    $32, %rsi
        subq    $4, %r8
        jz      .Lreduce

.Ltails:
        /* up to 3 scalar elements */
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rdx), %xmm6
        vmovsd  (%rsi), %xmm8
        vmulsd  %xmm0, %xmm4, %xmm10            /* r[i] * A          */
        vaddsd  %xmm8, %xmm10, %xmm8
        vmovsd  %xmm8, (%rsi)
        vmulsd  %xmm6, %xmm4, %xmm4             /* A * p             */
        vaddsd  %xmm13, %xmm4, %xmm13
        addq    $8, %rdi
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %r8
        jnz     .Ltails

        /* ---- horizontal reduction -> q[i] ---- */
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vaddsd  %xmm13, %xmm2, %xmm2            /* scalar remainder  */
        vmovsd  %xmm2, (%rbx)                   /* q[i] = ...        */

        /* next row */
        addq    $8, %r15                        /* r++               */
        addq    $8, %rbx                        /* q++               */
        leaq    (%r12, %r14, 8), %r12           /* A += m            */
        decq    %r13
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
